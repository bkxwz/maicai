/// 单笔记账金额上限（超过 500 元视为误输入）
const double maxSingleTransactionAmount = 500.0;

/// 判断单笔金额是否超过允许上限（> 500 元）
bool isSingleAmountExceeded(double amount) {
  if (amount.isNaN || amount.isInfinite) return true;
  return amountToCents(amount) > amountToCents(maxSingleTransactionAmount);
}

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

const _cnDigits = ['零', '一', '二', '三', '四', '五', '六', '七', '八', '九'];

String _sectionToChinese(int num, {required bool isTopSection}) {
  if (num == 0) return '';
  final units = ['', '十', '百', '千'];
  final buffer = StringBuffer();
  var zeroPending = false;
  var n = num;
  final digits = <int>[];
  while (n > 0) {
    digits.add(n % 10);
    n ~/= 10;
  }

  for (var i = digits.length - 1; i >= 0; i--) {
    final d = digits[i];
    if (d == 0) {
      zeroPending = true;
    } else {
      if (zeroPending && buffer.isNotEmpty) {
        buffer.write('零');
      }
      zeroPending = false;
      // 10~19 在最高段读作「十」「十八」而非「一十八」
      if (isTopSection && i == 1 && digits.length == 2 && d == 1) {
        buffer.write('十');
      } else {
        buffer.write(_cnDigits[d]);
        buffer.write(units[i]);
      }
    }
  }
  return buffer.toString();
}

String _intToChinese(int value) {
  if (value <= 0) return '零';
  final wan = value ~/ 10000;
  final rest = value % 10000;
  final buffer = StringBuffer();
  if (wan > 0) {
    buffer.write(_sectionToChinese(wan, isTopSection: true));
    buffer.write('万');
    if (rest > 0 && rest < 1000) {
      buffer.write('零');
    }
  }
  if (rest > 0) {
    buffer.write(_sectionToChinese(rest, isTopSection: wan == 0));
  }
  return buffer.toString();
}

/// 将金额转换为自然中文语音文本，如 18 -> "十八元"、25.8 -> "二十五点八元"
String amountToChineseSpeech(double amount) {
  final rounded = roundAmount(amount);
  if (rounded <= 0) return '零元';

  final formatted = formatAmount(rounded);
  final parts = formatted.split('.');
  final intPart = int.tryParse(parts[0]) ?? 0;
  final intSpeech = _intToChinese(intPart);

  if (parts.length == 1) {
    return '$intSpeech元';
  }

  final decBuffer = StringBuffer();
  for (final ch in parts[1].split('')) {
    final digit = int.tryParse(ch);
    if (digit != null) {
      decBuffer.write(_cnDigits[digit]);
    }
  }
  return '$intSpeech点${decBuffer.toString()}元';
}

const _charToToken = <String, String>{
  '零': '0',
  '一': '1',
  '二': '2',
  '三': '3',
  '四': '4',
  '五': '5',
  '六': '6',
  '七': '7',
  '八': '8',
  '九': '9',
  '十': '10',
  '百': '100',
  '千': '1000',
  '万': '10000',
  '点': 'dot',
  '元': 'yuan',
};

/// 将金额转换为离线粤语音频片段标识列表，如 18 -> ['10', '8', 'yuan']
List<String> amountToSpeechTokens(double amount) {
  final speech = amountToChineseSpeech(amount);
  final tokens = <String>[];
  for (final ch in speech.split('')) {
    final token = _charToToken[ch];
    if (token != null) {
      tokens.add(token);
    }
  }
  return tokens;
}
