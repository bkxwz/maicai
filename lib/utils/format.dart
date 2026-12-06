/// 将金额四舍五入到分（两位小数），避免浮点累加误差
double roundAmount(double amount) {
  if (amount.isNaN || amount.isInfinite) return 0;
  return (amount * 100).round() / 100.0;
}

/// 金额转为分（整数）
int amountToCents(double amount) {
  if (amount.isNaN || amount.isInfinite) return 0;
  return (amount * 100).round();
}

/// 分转为元
double centsToAmount(int cents) => cents / 100.0;

/// 金额格式化：整数不显示小数，有小数最多显示两位并去除末尾 0
String formatAmount(double amount) {
  final rounded = roundAmount(amount);
  if ((rounded - rounded.truncateToDouble()).abs() < 1e-9) {
    return rounded.toInt().toString();
  }
  var s = rounded.toStringAsFixed(2);
  s = s.replaceAll(RegExp(r'0+$'), '');
  if (s.endsWith('.')) {
    s = s.substring(0, s.length - 1);
  }
  return s;
}

/// 格式化日期键 yyyy-MM-dd
String formatDateKey(DateTime date) {
  final y = date.year.toString().padLeft(4, '0');
  final m = date.month.toString().padLeft(2, '0');
  final d = date.day.toString().padLeft(2, '0');
  return '$y-$m-$d';
}

/// 校验日期键是否为合法的 yyyy-MM-dd
bool isValidDateKey(String dateStr) {
  final match = RegExp(r'^(\d{4})-(\d{2})-(\d{2})$').firstMatch(dateStr);
  if (match == null) return false;
  final year = int.parse(match.group(1)!);
  final month = int.parse(match.group(2)!);
  final day = int.parse(match.group(3)!);
  if (month < 1 || month > 12 || day < 1 || day > 31) return false;
  final parsed = DateTime(year, month, day);
  return parsed.year == year && parsed.month == month && parsed.day == day;
}
