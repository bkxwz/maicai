/// 菜品配置信息
class VegetableInfo {
  final String name;
  final String imageKey;
  final String emoji;
  final String legacyField;

  const VegetableInfo({
    required this.name,
    required this.imageKey,
    required this.emoji,
    required this.legacyField,
  });

  String get assetPath => 'assets/images/${imageKey}_80.png';
}

/// 菜品统一配置（单一数据源）
class VegetableConfig {
  static const List<VegetableInfo> all = [
    VegetableInfo(
      name: '豆角',
      imageKey: 'doujiao',
      emoji: '🫘',
      legacyField: 'doubang',
    ),
    VegetableInfo(
      name: '菜心',
      imageKey: 'caixin',
      emoji: '🥬',
      legacyField: 'caixin',
    ),
    VegetableInfo(
      name: '白菜',
      imageKey: 'baicai',
      emoji: '🥦',
      legacyField: 'baicai',
    ),
    VegetableInfo(
      name: '瓜软',
      imageKey: 'guaruan',
      emoji: '🥒',
      legacyField: 'guaruan',
    ),
    VegetableInfo(
      name: '白瓜',
      imageKey: 'baigua',
      emoji: '🍈',
      legacyField: 'baigua',
    ),
  ];

  static final Map<String, VegetableInfo> _byName = {
    for (final v in all) v.name: v,
  };

  static bool isValidName(String name) => _byName.containsKey(name);

  static VegetableInfo? findByName(String name) => _byName[name];

  static String getAssetPath(String name) =>
      _byName[name]?.assetPath ?? all.first.assetPath;
}
