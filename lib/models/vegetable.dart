/// 菜品配置信息（支持内置图片、用户自定义图片、无图文字图标）
class VegetableInfo {
  final String name;
  final String? imageKey;
  final String? imageBase64;
  final String emoji;
  final String? legacyField;
  final bool isBuiltIn;
  final bool hidden;

  const VegetableInfo({
    required this.name,
    this.imageKey,
    this.imageBase64,
    this.emoji = '🥬',
    this.legacyField,
    this.isBuiltIn = false,
    this.hidden = false,
  });

  String? get assetPath =>
      (imageKey != null && imageKey!.isNotEmpty)
          ? 'assets/images/${imageKey}_80.png'
          : null;

  bool get hasCustomImage =>
      imageBase64 != null && imageBase64!.trim().isNotEmpty;

  VegetableInfo copyWith({
    String? name,
    String? imageKey,
    String? imageBase64,
    bool clearCustomImage = false,
    String? emoji,
    String? legacyField,
    bool? isBuiltIn,
    bool? hidden,
  }) {
    return VegetableInfo(
      name: name ?? this.name,
      imageKey: imageKey ?? this.imageKey,
      imageBase64:
          clearCustomImage ? null : (imageBase64 ?? this.imageBase64),
      emoji: emoji ?? this.emoji,
      legacyField: legacyField ?? this.legacyField,
      isBuiltIn: isBuiltIn ?? this.isBuiltIn,
      hidden: hidden ?? this.hidden,
    );
  }

  factory VegetableInfo.fromJson(Map<String, dynamic> json) {
    final name = (json['name'] as String? ?? '').trim();
    final builtIn = VegetableConfig.findBuiltIn(name);
    return VegetableInfo(
      name: name,
      imageKey: json['imageKey'] as String? ?? builtIn?.imageKey,
      imageBase64: json['imageBase64'] as String?,
      emoji: json['emoji'] as String? ?? builtIn?.emoji ?? '🥬',
      legacyField: json['legacyField'] as String? ?? builtIn?.legacyField,
      isBuiltIn: json['isBuiltIn'] as bool? ?? (builtIn != null),
      hidden: json['hidden'] as bool? ?? false,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'name': name,
      if (imageKey != null) 'imageKey': imageKey,
      if (imageBase64 != null) 'imageBase64': imageBase64,
      'emoji': emoji,
      if (legacyField != null) 'legacyField': legacyField,
      'isBuiltIn': isBuiltIn,
      if (hidden) 'hidden': true,
    };
  }
}

/// 内置菜品默认配置
class VegetableConfig {
  static const List<VegetableInfo> defaults = [
    VegetableInfo(
      name: '豆角',
      imageKey: 'doujiao',
      emoji: '🫘',
      legacyField: 'doubang',
      isBuiltIn: true,
    ),
    VegetableInfo(
      name: '菜心',
      imageKey: 'caixin',
      emoji: '🥬',
      legacyField: 'caixin',
      isBuiltIn: true,
    ),
    VegetableInfo(
      name: '白菜',
      imageKey: 'baicai',
      emoji: '🥦',
      legacyField: 'baicai',
      isBuiltIn: true,
    ),
    VegetableInfo(
      name: '瓜软',
      imageKey: 'guaruan',
      emoji: '🥒',
      legacyField: 'guaruan',
      isBuiltIn: true,
    ),
    VegetableInfo(
      name: '白瓜',
      imageKey: 'baigua',
      emoji: '🍈',
      legacyField: 'baigua',
      isBuiltIn: true,
    ),
  ];

  /// 兼容旧引用
  static const List<VegetableInfo> all = defaults;

  static final Map<String, VegetableInfo> _builtInByName = {
    for (final v in defaults) v.name: v,
  };

  static VegetableInfo? findBuiltIn(String name) => _builtInByName[name];

  /// 根据菜名获取展示信息：优先内置配置，未知菜品返回无图文字图标配置
  static VegetableInfo fallbackForName(String name) {
    return _builtInByName[name] ?? VegetableInfo(name: name);
  }
}
