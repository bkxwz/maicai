import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:li_cal/models/record.dart';
import 'package:li_cal/services/export_service.dart';
import 'package:li_cal/services/storage_service.dart';
import 'package:li_cal/services/vegetable_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    StorageService.clearCache();
    VegetableService.clearCache();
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

    test('exports custom vegetables dynamically in JSON, CSV, and summary', () async {
      await VegetableService.addVegetable(name: '西红柿');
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
          vegetable: '西红柿',
          amount: 18,
          timestamp: 2000,
        ),
      );

      final jsonStr = await ExportService.generateJsonBackup();
      final decoded = jsonDecode(jsonStr) as List<dynamic>;
      expect(decoded.length, 2);

      final csv = await ExportService.generateCsv();
      expect(csv, contains('西红柿(元)'));
      expect(csv, contains('2026-03-27,12.5,0,0,0,0,18,30.5'));

      final summary = await ExportService.generateSummary();
      expect(summary, contains('累计收入：30.5 元'));
      expect(summary, contains('西红柿：18 元'));
    });
  });
}
