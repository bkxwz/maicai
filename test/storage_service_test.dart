import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:li_cal/models/record.dart';
import 'package:li_cal/services/storage_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    StorageService.clearCache();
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

    test('aggregates daily records accurately by date', () async {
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
          vegetable: '豆角',
          amount: 20.2,
          timestamp: 2000,
        ),
      );
      await StorageService.addTransaction(
        Transaction(
          id: 't3',
          date: '2026-03-26',
          vegetable: '白菜',
          amount: 15,
          timestamp: 500,
        ),
      );

      final records = await StorageService.getAllRecords();
      expect(records.length, 2);
      expect(records.first.date, '2026-03-27');
      expect(records.first.doubang, 30.3);
      expect(records.last.date, '2026-03-26');
      expect(records.last.baicai, 15.0);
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
    test('deduplicates repeated imports and rejects invalid records', () async {
      final payload = [
        {
          'id': 'imp_1',
          'date': '2026-03-27',
          'vegetable': '豆角',
          'amount': 12.5,
          'timestamp': 1000,
        },
        {
          'date': 'invalid-date',
          'vegetable': '豆角',
          'amount': 10,
        },
        {
          'date': '2026-03-27',
          'vegetable': '未知蔬菜',
          'amount': 10,
        },
        {
          'date': '2026-03-27',
          'vegetable': '菜心',
          'amount': -5,
        },
      ];

      final first = await StorageService.importFromJson(payload);
      expect(first.importedCount, 1);
      expect(first.skippedDuplicateCount, 0);
      expect(first.skippedInvalidCount, 3);

      // Re-importing the exact same payload should skip duplicates
      final second = await StorageService.importFromJson(payload);
      expect(second.importedCount, 0);
      expect(second.skippedDuplicateCount, 1);
      expect(second.skippedInvalidCount, 3);

      final all = await StorageService.getAllTransactions();
      expect(all.length, 1);
    });
  });
}
