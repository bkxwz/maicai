/// 总收入与单菜明细共用的时间范围粒度
enum IncomeGranularity { week, month, year, all, custom }

/// 格式化简短日期（例如 4月12日 或 2026年4月12日）
String formatShortPeriodDate(DateTime date, {required bool showYear}) {
  if (showYear) {
    return '${date.year}年${date.month}月${date.day}日';
  }
  return '${date.month}月${date.day}日';
}

/// 计算指定粒度 + 偏移量的起止日期（含首尾）
(DateTime start, DateTime end) computePeriodBounds(
  IncomeGranularity granularity,
  int offset, {
  DateTime? customStart,
  DateTime? customEnd,
  DateTime? now,
}) {
  final current = now ?? DateTime.now();
  final today = DateTime(current.year, current.month, current.day);

  switch (granularity) {
    case IncomeGranularity.week:
      final thisMonday = today.subtract(Duration(days: today.weekday - 1));
      final start = thisMonday.add(Duration(days: offset * 7));
      final end = offset == 0 ? today : start.add(const Duration(days: 6));
      return (start, end);
    case IncomeGranularity.month:
      final start = DateTime(current.year, current.month + offset, 1);
      final end =
          offset == 0 ? today : DateTime(start.year, start.month + 1, 0);
      return (start, end);
    case IncomeGranularity.year:
      final year = current.year + offset;
      final start = DateTime(year, 1, 1);
      final end = offset == 0 ? today : DateTime(year, 12, 31);
      return (start, end);
    case IncomeGranularity.custom:
      return (customStart ?? today, customEnd ?? today);
    case IncomeGranularity.all:
      return (DateTime(2000, 1, 1), today);
  }
}

/// 生成当前时间范围的展示标题
String formatPeriodTitle(
  IncomeGranularity granularity,
  DateTime start,
  DateTime end, {
  DateTime? now,
  DateTime? earliestAll,
  DateTime? latestAll,
}) {
  final current = now ?? DateTime.now();
  final today = DateTime(current.year, current.month, current.day);

  if (granularity == IncomeGranularity.all) {
    if (earliestAll != null && latestAll != null) {
      return '${formatShortPeriodDate(earliestAll, showYear: true)} - ${formatShortPeriodDate(latestAll, showYear: true)}';
    }
    return '全部历史';
  }

  final showYear = granularity == IncomeGranularity.year ||
      start.year != today.year ||
      end.year != today.year;

  switch (granularity) {
    case IncomeGranularity.week:
      return '${formatShortPeriodDate(start, showYear: showYear)} - ${formatShortPeriodDate(end, showYear: showYear)}';
    case IncomeGranularity.month:
      return '${start.year}年${start.month}月';
    case IncomeGranularity.year:
      return '${start.year}年';
    case IncomeGranularity.custom:
      return '${formatShortPeriodDate(start, showYear: showYear)} - ${formatShortPeriodDate(end, showYear: showYear)}';
    case IncomeGranularity.all:
      return '全部历史';
  }
}
