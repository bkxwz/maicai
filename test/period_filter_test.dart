import 'package:flutter_test/flutter_test.dart';
import 'package:li_cal/utils/period_filter.dart';

void main() {
  final fixedNow = DateTime(2026, 12, 8, 18, 30); // 周二

  group('computePeriodBounds', () {
    test('week bounds cover Monday to today for offset 0 and full week for -1', () {
      final (curStart, curEnd) =
          computePeriodBounds(IncomeGranularity.week, 0, now: fixedNow);
      expect(curStart, DateTime(2026, 12, 7));
      expect(curEnd, DateTime(2026, 12, 8));

      final (prevStart, prevEnd) =
          computePeriodBounds(IncomeGranularity.week, -1, now: fixedNow);
      expect(prevStart, DateTime(2026, 11, 30));
      expect(prevEnd, DateTime(2026, 12, 6));
    });

    test('month bounds cover 1st to today for offset 0 and full month for -1', () {
      final (curStart, curEnd) =
          computePeriodBounds(IncomeGranularity.month, 0, now: fixedNow);
      expect(curStart, DateTime(2026, 12, 1));
      expect(curEnd, DateTime(2026, 12, 8));

      final (prevStart, prevEnd) =
          computePeriodBounds(IncomeGranularity.month, -1, now: fixedNow);
      expect(prevStart, DateTime(2026, 11, 1));
      expect(prevEnd, DateTime(2026, 11, 30));
    });

    test('year bounds cover Jan 1 to today for offset 0 and full year for -1', () {
      final (curStart, curEnd) =
          computePeriodBounds(IncomeGranularity.year, 0, now: fixedNow);
      expect(curStart, DateTime(2026, 1, 1));
      expect(curEnd, DateTime(2026, 12, 8));

      final (prevStart, prevEnd) =
          computePeriodBounds(IncomeGranularity.year, -1, now: fixedNow);
      expect(prevStart, DateTime(2025, 1, 1));
      expect(prevEnd, DateTime(2025, 12, 31));
    });

    test('custom bounds return provided start and end dates', () {
      final (start, end) = computePeriodBounds(
        IncomeGranularity.custom,
        0,
        customStart: DateTime(2026, 5, 1),
        customEnd: DateTime(2026, 5, 15),
        now: fixedNow,
      );
      expect(start, DateTime(2026, 5, 1));
      expect(end, DateTime(2026, 5, 15));
    });
  });

  group('formatPeriodTitle', () {
    test('formats month, year, week, custom, and all titles consistently', () {
      expect(
        formatPeriodTitle(
          IncomeGranularity.month,
          DateTime(2026, 12, 1),
          DateTime(2026, 12, 8),
          now: fixedNow,
        ),
        '2026年12月',
      );
      expect(
        formatPeriodTitle(
          IncomeGranularity.year,
          DateTime(2026, 1, 1),
          DateTime(2026, 12, 8),
          now: fixedNow,
        ),
        '2026年',
      );
      expect(
        formatPeriodTitle(
          IncomeGranularity.week,
          DateTime(2026, 12, 7),
          DateTime(2026, 12, 8),
          now: fixedNow,
        ),
        '12月7日 - 12月8日',
      );
      expect(
        formatPeriodTitle(
          IncomeGranularity.all,
          fixedNow,
          fixedNow,
          now: fixedNow,
          earliestAll: DateTime(2026, 4, 12),
          latestAll: DateTime(2026, 12, 8),
        ),
        '2026年4月12日 - 2026年12月8日',
      );
    });
  });
}
