import 'package:flutter_test/flutter_test.dart';
import 'package:li_cal/models/record.dart';
import 'package:li_cal/models/vegetable.dart';

void main() {
  group('Transaction', () {
    test('generates unique ids even with same timestamp', () {
      const ts = 1700000000000;
      final t1 = Transaction(
        date: '2026-03-27',
        vegetable: '豆角',
        amount: 10.5,
        timestamp: ts,
      );
      final t2 = Transaction(
        date: '2026-03-27',
        vegetable: '豆角',
        amount: 10.5,
        timestamp: ts,
      );
      expect(t1.id, isNot(equals(t2.id)));
    });

    test('round-trips toJson and fromJson', () {
      final t = Transaction(
        id: 'tx_1',
        date: '2026-03-27',
        vegetable: '菜心',
        amount: 18.25,
        timestamp: 1700000000123,
      );
      final restored = Transaction.fromJson(t.toJson());
      expect(restored.id, t.id);
      expect(restored.date, t.date);
      expect(restored.vegetable, t.vegetable);
      expect(restored.amount, 18.25);
      expect(restored.timestamp, t.timestamp);
    });

    test('copyWith updates specified fields only', () {
      final t = Transaction(
        id: 'tx_1',
        date: '2026-03-27',
        vegetable: '豆角',
        amount: 10,
        timestamp: 1000,
      );
      final updated = t.copyWith(amount: 22.5, vegetable: '白菜');
      expect(updated.id, 'tx_1');
      expect(updated.date, '2026-03-27');
      expect(updated.vegetable, '白菜');
      expect(updated.amount, 22.5);
      expect(updated.timestamp, 1000);
    });
  });

  group('DailyRecord', () {
    test('computes exact total without floating point drift', () {
      final record = DailyRecord(
        date: '2026-03-27',
        doubang: 0.1,
        caixin: 0.2,
        baicai: 10.3,
        guaruan: 5.4,
        baigua: 4.0,
      );
      expect(record.total, 20.0);
      expect(record.getVegetableAmount('豆角'), 0.1);
      expect(record.getVegetableAmount('不存在'), 0);
    });

    test('fromJson supports legacy field names', () {
      final record = DailyRecord.fromJson({
        'date': '2026-03-27',
        'doubang': 12,
        'caixin': 8.5,
        'baicai': 0,
        'guaruan': 6,
        'baigua': 4.5,
      });
      expect(record.doubang, 12);
      expect(record.caixin, 8.5);
      expect(record.guaruan, 6);
      expect(record.baigua, 4.5);
      expect(record.total, 31.0);
    });
  });

  group('VegetableConfig', () {
    test('validates configured vegetables', () {
      expect(VegetableConfig.all.length, 5);
      expect(VegetableConfig.isValidName('豆角'), isTrue);
      expect(VegetableConfig.isValidName('白瓜'), isTrue);
      expect(VegetableConfig.isValidName('西红柿'), isFalse);
    });
  });
}
