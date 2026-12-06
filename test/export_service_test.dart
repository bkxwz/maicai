import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:li_cal/models/record.dart';
import 'package:li_cal/services/export_service.dart';
import 'package:li_cal/services/storage_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    StorageService.clearCache();
  });

  group('ExportService', () {
    test('generateSummary returns empty hint when no records exist', () async {
      final summary = await ExportService.generateSummary();
      expect(summary, '暂无卖菜记录');
    });

    test('generateJsonBackup and generateCsv throw when empty', () async {
      expect(() => ExportService.generateJsonBackup(), throwsException);
      expect(() => ExportService.generateCsv(), throwsException);
    });

    test('generates valid JSON backup, CSV, and text summary', () async {
      await StorageService.addTransaction(
        Transaction(
          id: 'e1',
          date: '2026-03-27',
          vegetable: '豆角',
          amount: 12.5,
          timestamp: 1000,
        ),
      );
      await StorageService.addTransaction(
        Transaction(
          id: 'e2',
          date: '2026-03-27',
          vegetable: '菜心',
          amount: 8,
          timestamp: 2000,
        ),
      );

      final jsonStr = await ExportService.generateJsonBackup();
      final decoded = jsonDecode(jsonStr) as List<dynamic>;
      expect(decoded.length, 2);

      final csv = await ExportService.generateCsv();
      expect(csv, contains('日期,豆角(元),菜心(元),白菜(元),瓜软(元),白瓜(元),合计(元)'));
      expect(csv, contains('2026-03-27,12.5,8,0,0,0,20.5'));

      final summary = await ExportService.generateSummary();
      expect(summary, contains('累计收入：20.5 元'));
      expect(summary, contains('豆角：12.5 元'));
      expect(summary, contains('菜心：8 元'));
    });
  });
}
