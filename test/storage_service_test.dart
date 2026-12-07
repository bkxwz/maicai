import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:li_cal/models/record.dart';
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

  group('StorageService CRUD', () {
    test('adds, reads, updates, and deletes transactions', () async {
      final tx = Transaction(
        id: 't1',
        date: '2026-03-27',
        vegetable: '豆角',
        amount: 25.5,
        timestamp: 1000,
      );
      await StorageService.addTransaction(tx);

      var list = await StorageService.getAllTransactions();
      expect(list.length, 1);
      expect(list.first.amount, 25.5);

      final updated = tx.copyWith(amount: 30.0, vegetable: '菜心');
      final ok = await StorageService.updateTransaction(updated);
      expect(ok, isTrue);

      list = await StorageService.getAllTransactions();
      expect(list.first.amount, 30.0);
      expect(list.first.vegetable, '菜心');

      await StorageService.deleteTransaction('t1');
      list = await StorageService.getAllTransactions();
      expect(list, isEmpty);
    });

    test('aggregates daily records accurately by date including custom veg', () async {
      await StorageService.addTransaction(
        Transaction(
          id: 't1',
          date: '2026-03-27',
          vegetable: '豆角',
          amount: 10.1,
          timestamp: 1000,
        ),
      );
      await StorageService.addTransaction(
        Transaction(
          id: 't2',
          date: '2026-03-27',
          vegetable: '西红柿',
          amount: 20.2,
          timestamp: 2000,
        ),
      );

      final records = await StorageService.getAllRecords();
      expect(records.length, 1);
      expect(records.first.doubang, 10.1);
      expect(records.first.getVegetableAmount('西红柿'), 20.2);
      expect(records.first.total, 30.3);
    });

    test('skips corrupted entries without crashing', () async {
      SharedPreferences.setMockInitialValues({
        'vegetable_transactions': [
          'not-valid-json',
          jsonEncode({
            'id': 'ok1',
            'date': '2026-03-27',
            'vegetable': '白瓜',
            'amount': 12,
            'timestamp': 1000,
          }),
        ],
      });
      StorageService.clearCache();

      final list = await StorageService.getAllTransactions();
      expect(list.length, 1);
      expect(list.first.id, 'ok1');
    });
  });

  group('StorageService importFromJson', () {
    test('auto-adds new custom vegetables, deduplicates, and rejects invalid', () async {
      final payload = [
        {
          'id': 'imp_1',
          'date': '2026-03-27',
          'vegetable': '豆角',
          'amount': 12.5,
          'timestamp': 1000,
        },
        {
          'id': 'imp_2',
          'date': '2026-03-27',
          'vegetable': '西红柿',
          'amount': 18,
          'timestamp': 2000,
        },
        {
          'date': 'invalid-date',
          'vegetable': '豆角',
          'amount': 10,
        },
        {
          'date': '2026-03-27',
          'vegetable': '   ',
          'amount': 10,
        },
        {
          'date': '2026-03-27',
          'vegetable': '菜心',
          'amount': -5,
        },
      ];

      final first = await StorageService.importFromJson(payload);
      expect(first.importedCount, 2);
      expect(first.addedVegetableCount, 1);
      expect(first.skippedDuplicateCount, 0);
      expect(first.skippedInvalidCount, 3);

      final vegs = await VegetableService.getVegetables();
      final tomato = vegs.firstWhere((v) => v.name == '西红柿');
      expect(tomato.assetPath, isNull);
      expect(tomato.hasCustomImage, isFalse);

      // Re-importing the exact same payload should skip duplicates
      final second = await StorageService.importFromJson(payload);
      expect(second.importedCount, 0);
      expect(second.addedVegetableCount, 0);
      expect(second.skippedDuplicateCount, 2);
      expect(second.skippedInvalidCount, 3);
    });
  });
}
