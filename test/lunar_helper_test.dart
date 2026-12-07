import 'package:flutter_test/flutter_test.dart';
import 'package:li_cal/utils/lunar_helper.dart';

void main() {
  group('LunarHelper', () {
    test('formats lunar date string correctly', () {
      final date = DateTime(2026, 2, 17); // 2026年春节：农历正月初一
      expect(LunarHelper.getLunarDate(date), '农历正月初一');
      expect(LunarHelper.getLunarMonth(date), '正');
      expect(LunarHelper.getLunarDay(date), '初一');
      expect(
        LunarHelper.getFullDateString(date),
        '2026年2月17日 农历正月初一',
      );
    });
  });
}
