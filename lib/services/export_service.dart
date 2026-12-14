import 'dart:convert';
import 'dart:io';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import '../models/record.dart';
import '../models/vegetable.dart';
import '../utils/format.dart';
import 'storage_service.dart';
import 'vegetable_service.dart';

/// 导出 JSON 账本到手机存储的结果
class JsonSaveResult {
  final String fileName;
  final String displayPath;
  final int recordCount;
  final bool savedToDownloads;
  final String? uri;

  const JsonSaveResult({
    required this.fileName,
    required this.displayPath,
    required this.recordCount,
    required this.savedToDownloads,
    this.uri,
  });
}

class ExportService {
  static const MethodChannel localStorageChannel =
      MethodChannel('com.lijia.guacaibao/local_storage');
  static const String backupSubDir = '瓜菜宝';

  /// 生成可读的 JSON 账本文件名（如：瓜菜宝账本_20261214_113500.json）
  static String buildJsonBackupFileName([DateTime? now]) {
    final t = now ?? DateTime.now();
    final y = t.year.toString().padLeft(4, '0');
    final m = t.month.toString().padLeft(2, '0');
    final d = t.day.toString().padLeft(2, '0');
    final hh = t.hour.toString().padLeft(2, '0');
    final mm = t.minute.toString().padLeft(2, '0');
    final ss = t.second.toString().padLeft(2, '0');
    return '瓜菜宝账本_$y$m${d}_$hh$mm$ss.json';
  }

  /// 合并当前配置菜品与历史记录中出现过的所有菜品（保证导出不遗漏任何新/旧菜品）
  static Future<List<VegetableInfo>> _collectAllVegetables(
    List<DailyRecord> records,
  ) async {
    final configured = await VegetableService.getVegetables();
    final seen = configured.map((v) => v.name).toSet();
    final result = List<VegetableInfo>.from(configured);

    for (final record in records) {
      for (final entry in record.amounts.entries) {
        if (entry.value > 0 && seen.add(entry.key)) {
          result.add(VegetableConfig.fallbackForName(entry.key));
        }
      }
    }
    return result;
  }

  /// 生成所有交易记录的 JSON 备份字符串
  static Future<String> generateJsonBackup({bool pretty = false}) async {
    final transactions = await StorageService.getAllTransactions();
    if (transactions.isEmpty) {
      throw Exception('暂无记录可导出');
    }
    final data = transactions.map((t) => t.toJson()).toList();
    if (pretty) {
      return const JsonEncoder.withIndent('  ').convert(data);
    }
    return jsonEncode(data);
  }

  /// 导出 JSON 格式账本保存到手机存储
  /// - Android 10+ (API 29+)：通过 MediaStore.Downloads 一键直存 Download/瓜菜宝/，无需申请权限
  /// - Android 9 及以下或其他平台：回退调用系统文件保存选择器（SAF）
  /// - 用户在选择器中取消时返回 null
  static Future<JsonSaveResult?> saveJsonToPhoneStorage({
    DateTime? now,
    @visibleForTesting bool? isAndroidOverride,
    @visibleForTesting
    Future<String?> Function(String fileName, Uint8List bytes)?
        fallbackSaveFile,
  }) async {
    final transactions = await StorageService.getAllTransactions();
    if (transactions.isEmpty) {
      throw Exception('暂无记录可导出');
    }

    final jsonStr = const JsonEncoder.withIndent('  ')
        .convert(transactions.map((t) => t.toJson()).toList());
    final fileName = buildJsonBackupFileName(now);

    if (kIsWeb) {
      await Clipboard.setData(ClipboardData(text: jsonStr));
      throw Exception('网页端暂不支持直接写入手机存储，已为您复制到剪贴板');
    }

    final isAndroid = isAndroidOverride ?? Platform.isAndroid;
    if (isAndroid) {
      try {
        final raw =
            await localStorageChannel.invokeMapMethod<String, dynamic>(
          'saveToDownloads',
          <String, dynamic>{
            'fileName': fileName,
            'content': jsonStr,
            'subDir': backupSubDir,
          },
        );
        if (raw != null) {
          final actualName = (raw['fileName'] as String?) ?? fileName;
          final displayPath = (raw['displayPath'] as String?) ??
              'Download/$backupSubDir/$actualName';
          return JsonSaveResult(
            fileName: actualName,
            displayPath: displayPath,
            recordCount: transactions.length,
            savedToDownloads: true,
            uri: raw['uri'] as String?,
          );
        }
      } on PlatformException catch (e) {
        if (e.code != 'UNSUPPORTED_SDK' && e.code != 'SAVE_FAILED') {
          rethrow;
        }
      } on MissingPluginException {
        // 非原生宿主或单元测试场景回退至文件选择器
      }
    }

    final bytes = Uint8List.fromList(utf8.encode(jsonStr));
    final savedPath = fallbackSaveFile != null
        ? await fallbackSaveFile(fileName, bytes)
        : await FilePicker.platform.saveFile(
            dialogTitle: '保存账本到手机存储',
            fileName: fileName,
            type: FileType.custom,
            allowedExtensions: const ['json'],
            bytes: bytes,
          );

    if (savedPath == null || savedPath.trim().isEmpty) {
      return null;
    }

    // 桌面端 file_picker.saveFile 仅返回路径，需补写文件内容
    if (fallbackSaveFile == null && !isAndroid && !Platform.isIOS) {
      final outFile = File(savedPath);
      if (!await outFile.exists() || await outFile.length() == 0) {
        await outFile.writeAsBytes(bytes, flush: true);
      }
    }

    final displayPath = savedPath.startsWith('content://')
        ? '所选文件夹/$fileName'
        : savedPath;

    return JsonSaveResult(
      fileName: fileName,
      displayPath: displayPath,
      recordCount: transactions.length,
      savedToDownloads: false,
      uri: savedPath.startsWith('content://') ? savedPath : null,
    );
  }

  /// 生成 CSV 表格文本（按日汇总，动态包含所有自定义及历史菜品）
  static Future<String> generateCsv() async {
    final records = await StorageService.getAllRecords();
    if (records.isEmpty) {
      throw Exception('暂无记录可导出');
    }

    final vegetables = await _collectAllVegetables(records);
    final buffer = StringBuffer();
    final headerCols = [
      '日期',
      for (final v in vegetables) '${v.name}(元)',
      '合计(元)',
    ];
    buffer.writeln(headerCols.join(','));

    for (final record in records) {
      final rowCols = [
        record.date,
        for (final v in vegetables)
          formatAmount(record.getVegetableAmount(v.name)),
        formatAmount(record.total),
      ];
      buffer.writeln(rowCols.join(','));
    }

    return buffer.toString();
  }

  /// 复制 JSON 备份到剪贴板（可直接用于另一台设备粘贴导入，支持全平台含 Web）
  static Future<int> copyJsonToClipboard() async {
    final transactions = await StorageService.getAllTransactions();
    if (transactions.isEmpty) {
      throw Exception('暂无记录可导出');
    }
    final jsonStr = jsonEncode(transactions.map((t) => t.toJson()).toList());
    await Clipboard.setData(ClipboardData(text: jsonStr));
    return transactions.length;
  }

  /// 分享 JSON 备份（移动端导出为 .json 文件，Web 端复制并分享文本）
  static Future<void> shareJson() async {
    final jsonStr = await generateJsonBackup();

    if (kIsWeb) {
      await Clipboard.setData(ClipboardData(text: jsonStr));
      await Share.share(jsonStr, subject: '卖菜记账备份数据');
      return;
    }

    final directory = await getTemporaryDirectory();
    final timestamp = DateTime.now().millisecondsSinceEpoch;
    final file = File('${directory.path}/卖菜记账_$timestamp.json');
    await file.writeAsString(jsonStr, encoding: utf8);

    await Share.shareXFiles(
      [XFile(file.path, mimeType: 'application/json')],
      text: '卖菜记账数据备份',
    );
  }

  /// 导出并分享 CSV 文件（Web 端降级为分享文本）
  static Future<void> exportAndShareCsv() async {
    final csvStr = await generateCsv();

    if (kIsWeb) {
      await Clipboard.setData(ClipboardData(text: csvStr));
      await Share.share(csvStr, subject: '卖菜记账CSV表格');
      return;
    }

    final directory = await getTemporaryDirectory();
    final timestamp = DateTime.now().millisecondsSinceEpoch;
    final csvFile = File('${directory.path}/卖菜记账_$timestamp.csv');
    // 添加 UTF-8 BOM，避免 Excel 打开中文乱码
    await csvFile.writeAsString('\uFEFF$csvStr', encoding: utf8);

    await Share.shareXFiles(
      [XFile(csvFile.path, mimeType: 'text/csv')],
      text: '卖菜记账表格导出（CSV）',
    );
  }

  /// 生成文字摘要（动态包含所有新菜品）
  static Future<String> generateSummary() async {
    final records = await StorageService.getAllRecords();
    if (records.isEmpty) {
      return '暂无卖菜记录';
    }

    final vegetables = await _collectAllVegetables(records);
    final buffer = StringBuffer();
    buffer.writeln('📊 卖菜记账统计');
    buffer.writeln('━━━━━━━━━━━━━━━━━━');

    final totalByVegCents = <String, int>{
      for (final v in vegetables) v.name: 0,
    };
    var grandTotalCents = 0;

    for (final record in records) {
      for (final v in vegetables) {
        final cents = amountToCents(record.getVegetableAmount(v.name));
        totalByVegCents[v.name] = (totalByVegCents[v.name] ?? 0) + cents;
        grandTotalCents += cents;
      }
    }

    buffer.writeln('📅 共记录 ${records.length} 天');
    buffer.writeln('💰 累计收入：${formatAmount(centsToAmount(grandTotalCents))} 元');
    buffer.writeln('');
    for (final v in vegetables) {
      final total = centsToAmount(totalByVegCents[v.name] ?? 0);
      buffer.writeln('${v.emoji} ${v.name}：${formatAmount(total)} 元');
    }
    buffer.writeln('');
    buffer.writeln('━━━━━━━━━━━━━━━━━━');

    buffer.writeln('📈 最近记录：');
    final recentRecords = records.take(7).toList();
    for (final record in recentRecords) {
      final date = DateTime.parse(record.date);
      buffer.writeln(
        '${date.year}/${date.month}/${date.day}：${formatAmount(record.total)}元',
      );
    }

    return buffer.toString();
  }

  /// 分享文字摘要
  static Future<void> shareSummary() async {
    final summary = await generateSummary();
    await Share.share(summary, subject: '卖菜记账统计');
  }
}
