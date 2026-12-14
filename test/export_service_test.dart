import 'dart:convert';
import 'package:flutter/services.dart';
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

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(ExportService.localStorageChannel, null);
  });

  group('ExportService', () {
    test('generateSummary returns empty hint when no records exist', () async {
      final summary = await ExportService.generateSummary();
      expect(summary, '暂无卖菜记录');
    });

    test('generateJsonBackup and generateCsv throw when empty', () async {
      expect(() => ExportService.generateJsonBackup(), throwsException);
      expect(() => ExportService.generateCsv(), throwsException);
      expect(() => ExportService.saveJsonToPhoneStorage(), throwsException);
    });

    test('buildJsonBackupFileName formats date and time with zero padding', () {
      final fileName = ExportService.buildJsonBackupFileName(
        DateTime(2026, 4, 5, 8, 9, 3),
      );
      expect(fileName, '瓜菜宝账本_20260405_080903.json');
    });

    test('exports custom vegetables dynamically in JSON, CSV, and summary',
        () async {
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

      final prettyJson = await ExportService.generateJsonBackup(pretty: true);
      expect(prettyJson, contains('\n'));
      expect((jsonDecode(prettyJson) as List<dynamic>).length, 2);

      final csv = await ExportService.generateCsv();
      expect(csv, contains('西红柿(元)'));
      expect(csv, contains('2026-03-27,12.5,0,0,0,0,18,30.5'));

      final summary = await ExportService.generateSummary();
      expect(summary, contains('累计收入：30.5 元'));
      expect(summary, contains('西红柿：18 元'));
    });

    test('saveJsonToPhoneStorage saves via Android MediaStore channel',
        () async {
      await VegetableService.addVegetable(name: '青椒');
      await StorageService.addTransaction(
        Transaction(
          id: 's1',
          date: '2026-12-14',
          vegetable: '青椒',
          amount: 26.5,
          timestamp: 3000,
        ),
      );

      MethodCall? capturedCall;
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(
        ExportService.localStorageChannel,
        (call) async {
          capturedCall = call;
          final args = Map<String, dynamic>.from(call.arguments as Map);
          return <String, String>{
            'uri': 'content://media/external/downloads/42',
            'fileName': args['fileName'] as String,
            'displayPath': 'Download/瓜菜宝/${args['fileName']}',
          };
        },
      );

      final result = await ExportService.saveJsonToPhoneStorage(
        now: DateTime(2026, 12, 14, 11, 35, 9),
        isAndroidOverride: true,
      );

      expect(capturedCall, isNotNull);
      expect(capturedCall!.method, 'saveToDownloads');
      final args = Map<String, dynamic>.from(capturedCall!.arguments as Map);
      expect(args['fileName'], '瓜菜宝账本_20261214_113509.json');
      expect(args['subDir'], '瓜菜宝');

      final exportedList = jsonDecode(args['content'] as String) as List;
      expect(exportedList.length, 1);
      expect((exportedList.first as Map)['vegetable'], '青椒');
      expect((exportedList.first as Map)['amount'], 26.5);

      expect(result, isNotNull);
      expect(result!.recordCount, 1);
      expect(result.savedToDownloads, isTrue);
      expect(result.fileName, '瓜菜宝账本_20261214_113509.json');
      expect(result.displayPath, 'Download/瓜菜宝/瓜菜宝账本_20261214_113509.json');
      expect(result.uri, 'content://media/external/downloads/42');

      // 验证导出的 JSON 可被完整导回（清空缓存后重导入）
      SharedPreferences.setMockInitialValues({});
      StorageService.clearCache();
      VegetableService.clearCache();
      final importRes = await StorageService.importFromJson(exportedList);
      expect(importRes.importedCount, 1);
      expect(importRes.addedVegetableCount, 1);
    });

    test(
        'saveJsonToPhoneStorage falls back to picker on Android 9 and below and handles cancel',
        () async {
      await StorageService.addTransaction(
        Transaction(
          id: 's2',
          date: '2026-12-14',
          vegetable: '豆角',
          amount: 15,
          timestamp: 4000,
        ),
      );

      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(
        ExportService.localStorageChannel,
        (call) async {
          throw PlatformException(
            code: 'UNSUPPORTED_SDK',
            message: 'Android 9 及以下',
          );
        },
      );

      String? pickedName;
      Uint8List? pickedBytes;
      final saved = await ExportService.saveJsonToPhoneStorage(
        now: DateTime(2026, 12, 14, 12, 0, 0),
        isAndroidOverride: true,
        fallbackSaveFile: (fileName, bytes) async {
          pickedName = fileName;
          pickedBytes = bytes;
          return 'content://com.android.externalstorage.documents/document/primary%3ADownload%2Fbackup.json';
        },
      );

      expect(pickedName, '瓜菜宝账本_20261214_120000.json');
      expect(pickedBytes, isNotNull);
      final decoded = jsonDecode(utf8.decode(pickedBytes!)) as List<dynamic>;
      expect(decoded.length, 1);

      expect(saved, isNotNull);
      expect(saved!.savedToDownloads, isFalse);
      expect(saved.recordCount, 1);
      expect(saved.displayPath, '所选文件夹/瓜菜宝账本_20261214_120000.json');
      expect(saved.uri, startsWith('content://'));

      final cancelled = await ExportService.saveJsonToPhoneStorage(
        now: DateTime(2026, 12, 14, 12, 0, 1),
        isAndroidOverride: true,
        fallbackSaveFile: (fileName, bytes) async => null,
      );
      expect(cancelled, isNull);
    });
  });
}
