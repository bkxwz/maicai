import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/record.dart';
import '../utils/format.dart';
import 'vegetable_service.dart';

/// 导入结果统计
class ImportResult {
  final int importedCount;
  final int skippedDuplicateCount;
  final int skippedInvalidCount;
  final int addedVegetableCount;

  const ImportResult({
    required this.importedCount,
    required this.skippedDuplicateCount,
    required this.skippedInvalidCount,
    this.addedVegetableCount = 0,
  });
}

class StorageService {
  static const String _transactionsKey = 'vegetable_transactions';

  /// 内存缓存，避免每次读写都全量反序列化
  static List<Transaction>? _cache;

  /// 清空内存缓存（主要用于测试或重置）
  static void clearCache() {
    _cache = null;
  }

  /// 获取所有交易记录（按时间倒序）
  static Future<List<Transaction>> getAllTransactions() async {
    if (_cache != null) {
      return List<Transaction>.from(_cache!);
    }

    final prefs = await SharedPreferences.getInstance();
    final jsonList = prefs.getStringList(_transactionsKey) ?? [];
    final transactions = <Transaction>[];

    for (final raw in jsonList) {
      try {
        final decoded = jsonDecode(raw);
        if (decoded is Map<String, dynamic>) {
          final t = Transaction.fromJson(decoded);
          if (isValidDateKey(t.date) &&
              t.vegetable.isNotEmpty &&
              t.amount > 0) {
            transactions.add(t);
          }
        }
      } catch (_) {
        // 单条数据损坏时跳过，防止整个列表无法打开
      }
    }

    transactions.sort((a, b) => b.timestamp.compareTo(a.timestamp));
    _cache = transactions;
    return List<Transaction>.from(transactions);
  }

  /// 添加交易记录
  static Future<void> addTransaction(Transaction transaction) async {
    final transactions = await getAllTransactions();
    transactions.add(transaction);
    await _saveTransactions(transactions);
  }

  /// 更新已有交易记录
  static Future<bool> updateTransaction(Transaction updated) async {
    final transactions = await getAllTransactions();
    final index = transactions.indexWhere((t) => t.id == updated.id);
    if (index == -1) return false;
    transactions[index] = updated;
    await _saveTransactions(transactions);
    return true;
  }

  /// 删除交易记录
  static Future<void> deleteTransaction(String id) async {
    final transactions = await getAllTransactions();
    transactions.removeWhere((t) => t.id == id);
    await _saveTransactions(transactions);
  }

  /// 获取某天的所有交易记录
  static Future<List<Transaction>> getTransactionsByDate(String date) async {
    final transactions = await getAllTransactions();
    return transactions.where((t) => t.date == date).toList();
  }

  /// 获取某菜品在时间范围内的交易记录（包含起止日期）
  static Future<List<Transaction>> getTransactionsByVegetableAndRange(
    String vegetable,
    DateTime start,
    DateTime end,
  ) async {
    final transactions = await getAllTransactions();
    final startStr = formatDateKey(start);
    final endStr = formatDateKey(end);
    return transactions
        .where(
          (t) =>
              t.vegetable == vegetable &&
              t.date.compareTo(startStr) >= 0 &&
              t.date.compareTo(endStr) <= 0,
        )
        .toList();
  }

  static Future<void> _saveTransactions(List<Transaction> transactions) async {
    transactions.sort((a, b) => b.timestamp.compareTo(a.timestamp));
    final prefs = await SharedPreferences.getInstance();
    final jsonList = transactions.map((t) => jsonEncode(t.toJson())).toList();
    await prefs.setStringList(_transactionsKey, jsonList);
    _cache = List<Transaction>.from(transactions);
  }

  static String _fingerprint(Transaction t) =>
      '${t.date}|${t.vegetable}|${amountToCents(t.amount)}|${t.timestamp}';

  /// 从 JSON 列表导入交易记录（支持任意新菜品，自动补齐菜品列表，带格式校验与去重）
  static Future<ImportResult> importFromJson(List<dynamic> jsonList) async {
    final transactions = await getAllTransactions();
    final existingIds = transactions.map((t) => t.id).toSet();
    final existingFingerprints = transactions.map(_fingerprint).toSet();

    var importedCount = 0;
    var skippedDuplicateCount = 0;
    var skippedInvalidCount = 0;
    final importedVegNames = <String>{};
    final baseTimestamp = DateTime.now().millisecondsSinceEpoch;

    for (var i = 0; i < jsonList.length; i++) {
      final item = jsonList[i];
      if (item is! Map) {
        skippedInvalidCount++;
        continue;
      }

      final date = item['date'];
      final rawVegetable = item['vegetable'];
      final rawAmount = item['amount'];
      final rawTs = item['timestamp'];
      final rawId = item['id'];

      final vegetable = rawVegetable is String ? rawVegetable.trim() : '';

      if (date is! String ||
          !isValidDateKey(date) ||
          vegetable.isEmpty ||
          rawAmount is! num ||
          rawAmount.isNaN ||
          rawAmount.isInfinite ||
          rawAmount <= 0) {
        skippedInvalidCount++;
        continue;
      }

      final ts = rawTs is int ? rawTs : baseTimestamp + i;
      final candidateId =
          (rawId is String && rawId.trim().isNotEmpty) ? rawId.trim() : null;

      final transaction = Transaction(
        id: candidateId,
        date: date,
        vegetable: vegetable,
        amount: rawAmount.toDouble(),
        timestamp: ts,
      );

      final fp = _fingerprint(transaction);
      if ((candidateId != null && existingIds.contains(candidateId)) ||
          existingFingerprints.contains(fp)) {
        skippedDuplicateCount++;
        continue;
      }

      transactions.add(transaction);
      existingIds.add(transaction.id);
      existingFingerprints.add(fp);
      importedVegNames.add(vegetable);
      importedCount++;
    }

    if (importedCount > 0) {
      await _saveTransactions(transactions);
    }

    // 导入数据中若出现本地没有的新菜品，自动加入菜品列表（无图时以菜名作为图标）
    final addedVegCount =
        await VegetableService.ensureVegetablesExist(importedVegNames);

    return ImportResult(
      importedCount: importedCount,
      skippedDuplicateCount: skippedDuplicateCount,
      skippedInvalidCount: skippedInvalidCount,
      addedVegetableCount: addedVegCount,
    );
  }

  /// 获取所有日汇总记录（按日期倒序）
  static Future<List<DailyRecord>> getAllRecords() async {
    final transactions = await getAllTransactions();
    final dailyCentsMap = <String, Map<String, int>>{};

    for (final t in transactions) {
      final dayMap = dailyCentsMap.putIfAbsent(t.date, () => <String, int>{});
      dayMap[t.vegetable] = (dayMap[t.vegetable] ?? 0) + amountToCents(t.amount);
    }

    final records = dailyCentsMap.entries.map((entry) {
      return DailyRecord(
        date: entry.key,
        amounts: {
          for (final kv in entry.value.entries) kv.key: centsToAmount(kv.value),
        },
      );
    }).toList()
      ..sort((a, b) => b.date.compareTo(a.date));

    return records;
  }

  /// 按日期获取日汇总记录
  static Future<DailyRecord?> getRecordByDate(String date) async {
    final transactions = await getTransactionsByDate(date);
    if (transactions.isEmpty) return null;

    final centsMap = <String, int>{};
    for (final t in transactions) {
      centsMap[t.vegetable] =
          (centsMap[t.vegetable] ?? 0) + amountToCents(t.amount);
    }

    return DailyRecord(
      date: date,
      amounts: {
        for (final kv in centsMap.entries) kv.key: centsToAmount(kv.value),
      },
    );
  }
}
