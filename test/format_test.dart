import 'package:flutter_test/flutter_test.dart';
import 'package:li_cal/utils/format.dart';

void main() {
  group('formatAmount & rounding', () {
    test('formats integers without decimal point', () {
      expect(formatAmount(0), '0');
      expect(formatAmount(12.0), '12');
      expect(formatAmount(100.00), '100');
    });

    test('formats decimals cleanly without trailing zeros', () {
      expect(formatAmount(12.5), '12.5');
      expect(formatAmount(12.50), '12.5');
      expect(formatAmount(12.34), '12.34');
      expect(formatAmount(0.1 + 0.2), '0.3');
    });

    test('handles NaN and infinity safely', () {
      expect(roundAmount(double.nan), 0);
      expect(roundAmount(double.infinity), 0);
      expect(amountToCents(double.nan), 0);
    });
  });

  group('date key helpers', () {
    test('formats date keys with zero padding', () {
      expect(formatDateKey(DateTime(2026, 3, 5)), '2026-03-05');
      expect(formatDateKey(DateTime(2026, 12, 31)), '2026-12-31');
    });

    test('validates real calendar dates', () {
      expect(isValidDateKey('2026-03-27'), isTrue);
      expect(isValidDateKey('2024-02-29'), isTrue);
      expect(isValidDateKey('2026-02-29'), isFalse);
      expect(isValidDateKey('2026-13-01'), isFalse);
      expect(isValidDateKey('2026-3-5'), isFalse);
      expect(isValidDateKey('invalid'), isFalse);
    });
  });
}
