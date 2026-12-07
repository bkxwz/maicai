import '../utils/format.dart';
import 'vegetable.dart';

/// 单笔交易记录
class Transaction {
  static int _idCounter = 0;

  final String id;        // 唯一ID
  final String date;      // 日期 yyyy-MM-dd
  final String vegetable; // 菜品名称（支持内置与自定义菜品）
  final double amount;    // 金额（元）
  final int timestamp;    // 时间戳（毫秒），用于排序

  Transaction({
    String? id,
    required this.date,
    required this.vegetable,
    required double amount,
    int? timestamp,
  })  : amount = roundAmount(amount),
        timestamp = timestamp ?? DateTime.now().millisecondsSinceEpoch,
        id = (id != null && id.isNotEmpty)
            ? id
            : _generateId(timestamp ?? DateTime.now().millisecondsSinceEpoch);

  static String _generateId(int ts) {
    _idCounter = (_idCounter + 1) % 100000;
    return '${ts}_$_idCounter';
  }

  Transaction copyWith({
    String? id,
    String? date,
    String? vegetable,
    double? amount,
    int? timestamp,
  }) {
    return Transaction(
      id: id ?? this.id,
      date: date ?? this.date,
      vegetable: vegetable ?? this.vegetable,
      amount: amount ?? this.amount,
      timestamp: timestamp ?? this.timestamp,
    );
  }

  factory Transaction.fromJson(Map<String, dynamic> json) {
    final ts = json['timestamp'] as int? ?? 0;
    return Transaction(
      id: json['id'] as String?,
      date: json['date'] as String,
      vegetable: (json['vegetable'] as String).trim(),
      amount: (json['amount'] as num).toDouble(),
      timestamp: ts,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'date': date,
      'vegetable': vegetable,
      'amount': amount,
      'timestamp': timestamp,
    };
  }
}

/// 每日汇总记录（支持动态菜品，同时兼容旧版 5 个固定字段）
class DailyRecord {
  final String date;
  final Map<String, double> amounts;

  DailyRecord({
    required this.date,
    Map<String, double>? amounts,
    double? doubang,
    double? caixin,
    double? baicai,
    double? guaruan,
    double? baigua,
  }) : amounts = Map.unmodifiable(_buildAmountsMap(
          amounts: amounts,
          doubang: doubang,
          caixin: caixin,
          baicai: baicai,
          guaruan: guaruan,
          baigua: baigua,
        ));

  static Map<String, double> _buildAmountsMap({
    Map<String, double>? amounts,
    double? doubang,
    double? caixin,
    double? baicai,
    double? guaruan,
    double? baigua,
  }) {
    final result = <String, double>{};
    for (final v in VegetableConfig.defaults) {
      result[v.name] = roundAmount(
        amounts?[v.name] ??
            _legacyParam(
              v.name,
              doubang: doubang,
              caixin: caixin,
              baicai: baicai,
              guaruan: guaruan,
              baigua: baigua,
            ),
      );
    }
    if (amounts != null) {
      for (final entry in amounts.entries) {
        final key = entry.key.trim();
        if (key.isNotEmpty) {
          result[key] = roundAmount(entry.value);
        }
      }
    }
    return result;
  }

  static double _legacyParam(
    String name, {
    double? doubang,
    double? caixin,
    double? baicai,
    double? guaruan,
    double? baigua,
  }) {
    switch (name) {
      case '豆角':
        return doubang ?? 0;
      case '菜心':
        return caixin ?? 0;
      case '白菜':
        return baicai ?? 0;
      case '瓜软':
        return guaruan ?? 0;
      case '白瓜':
        return baigua ?? 0;
      default:
        return 0;
    }
  }

  double get doubang => amounts['豆角'] ?? 0;
  double get caixin => amounts['菜心'] ?? 0;
  double get baicai => amounts['白菜'] ?? 0;
  double get guaruan => amounts['瓜软'] ?? 0;
  double get baigua => amounts['白瓜'] ?? 0;

  double get total {
    var cents = 0;
    for (final v in amounts.values) {
      cents += amountToCents(v);
    }
    return centsToAmount(cents);
  }

  double getVegetableAmount(String vegetable) => amounts[vegetable] ?? 0;

  DailyRecord copyWith({
    String? date,
    Map<String, double>? amounts,
  }) {
    return DailyRecord(
      date: date ?? this.date,
      amounts: amounts ?? this.amounts,
    );
  }

  factory DailyRecord.fromJson(Map<String, dynamic> json) {
    final map = <String, double>{};
    final rawAmounts = json['amounts'];
    if (rawAmounts is Map) {
      for (final entry in rawAmounts.entries) {
        final key = entry.key.toString().trim();
        final value = entry.value;
        if (key.isNotEmpty && value is num) {
          map[key] = value.toDouble();
        }
      }
    }
    for (final v in VegetableConfig.defaults) {
      if (!map.containsKey(v.name) && v.legacyField != null) {
        final legacyVal = json[v.legacyField];
        map[v.name] = (legacyVal is num) ? legacyVal.toDouble() : 0;
      }
    }
    return DailyRecord(
      date: json['date'] as String,
      amounts: map,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'date': date,
      for (final v in VegetableConfig.defaults)
        if (v.legacyField != null) v.legacyField!: getVegetableAmount(v.name),
      'amounts': amounts,
    };
  }
}
