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

    test('validates single transaction max limit of 500', () {
      expect(isSingleAmountExceeded(0), isFalse);
      expect(isSingleAmountExceeded(499.99), isFalse);
      expect(isSingleAmountExceeded(500), isFalse);
      expect(isSingleAmountExceeded(500.01), isTrue);
      expect(isSingleAmountExceeded(501), isTrue);
      expect(isSingleAmountExceeded(double.nan), isTrue);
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

  group('amountToChineseSpeech', () {
    test('converts common amounts to natural spoken Chinese', () {
      expect(amountToChineseSpeech(0), '零元');
      expect(amountToChineseSpeech(5), '五元');
      expect(amountToChineseSpeech(10), '十元');
      expect(amountToChineseSpeech(18), '十八元');
      expect(amountToChineseSpeech(26), '二十六元');
      expect(amountToChineseSpeech(100), '一百元');
      expect(amountToChineseSpeech(105), '一百零五元');
      expect(amountToChineseSpeech(110), '一百一十元');
      expect(amountToChineseSpeech(25.8), '二十五点八元');
      expect(amountToChineseSpeech(12.05), '十二点零五元');
      expect(amountToChineseSpeech(0.5), '零点五元');
      expect(amountToChineseSpeech(10000), '一万元');
    });

    test('maps amounts to offline Cantonese audio token sequence', () {
      expect(amountToSpeechTokens(18), ['10', '8', 'yuan']);
      expect(amountToSpeechTokens(26), ['2', '10', '6', 'yuan']);
      expect(amountToSpeechTokens(25.8), ['2', '10', '5', 'dot', '8', 'yuan']);
      expect(amountToSpeechTokens(105), ['1', '100', '0', '5', 'yuan']);
    });
  });
}
