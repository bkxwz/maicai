import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import '../models/vegetable.dart';
import '../utils/format.dart';
import 'storage_service.dart';

class ExportService {
  /// 生成所有交易记录的 JSON 备份字符串
  static Future<String> generateJsonBackup() async {
    final transactions = await StorageService.getAllTransactions();
    if (transactions.isEmpty) {
      throw Exception('暂无记录可导出');
    }
    return jsonEncode(transactions.map((t) => t.toJson()).toList());
  }

  /// 生成 CSV 表格文本（按日汇总）
  static Future<String> generateCsv() async {
    final records = await StorageService.getAllRecords();
    if (records.isEmpty) {
      throw Exception('暂无记录可导出');
    }

    final buffer = StringBuffer();
    final headerCols = [
      '日期',
      for (final v in VegetableConfig.all) '${v.name}(元)',
      '合计(元)',
    ];
    buffer.writeln(headerCols.join(','));

    for (final record in records) {
      final rowCols = [
        record.date,
        for (final v in VegetableConfig.all)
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

  /// 导出并分享 CSV + JSON 文件（Web 端降级为分享文本）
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

  /// 生成文字摘要（用于直接分享到微信/聊天）
  static Future<String> generateSummary() async {
    final records = await StorageService.getAllRecords();
    if (records.isEmpty) {
      return '暂无卖菜记录';
    }

    final buffer = StringBuffer();
    buffer.writeln('📊 卖菜记账统计');
    buffer.writeln('━━━━━━━━━━━━━━━━━━');

    final totalByVegCents = <String, int>{
      for (final v in VegetableConfig.all) v.name: 0,
    };
    var grandTotalCents = 0;

    for (final record in records) {
      for (final v in VegetableConfig.all) {
        final cents = amountToCents(record.getVegetableAmount(v.name));
        totalByVegCents[v.name] = (totalByVegCents[v.name] ?? 0) + cents;
        grandTotalCents += cents;
      }
    }

    buffer.writeln('📅 共记录 ${records.length} 天');
    buffer.writeln('💰 累计收入：${formatAmount(centsToAmount(grandTotalCents))} 元');
    buffer.writeln('');
    for (final v in VegetableConfig.all) {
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
