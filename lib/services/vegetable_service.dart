import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/vegetable.dart';

/// 菜品管理服务（支持增删改、自定义图片、导入时自动补齐新菜品）
class VegetableService {
  static const String _vegetablesKey = 'custom_vegetables_v1';

  static List<VegetableInfo>? _cache;

  static void clearCache() {
    _cache = null;
  }

  /// 获取当前展示的菜品列表
  static Future<List<VegetableInfo>> getVegetables() async {
    if (_cache != null) {
      return List<VegetableInfo>.from(_cache!);
    }

    final prefs = await SharedPreferences.getInstance();
    final rawList = prefs.getStringList(_vegetablesKey);

    if (rawList == null) {
      _cache = List<VegetableInfo>.from(VegetableConfig.defaults);
      return List<VegetableInfo>.from(_cache!);
    }

    final parsed = <VegetableInfo>[];
    final seen = <String>{};
    for (final raw in rawList) {
      try {
        final decoded = jsonDecode(raw);
        if (decoded is Map<String, dynamic>) {
          final info = VegetableInfo.fromJson(decoded);
          if (info.name.isNotEmpty && seen.add(info.name)) {
            parsed.add(info);
          }
        }
      } catch (_) {
        // 跳过损坏项
      }
    }

    _cache = parsed;
    return List<VegetableInfo>.from(parsed);
  }

  static Future<void> _saveVegetables(List<VegetableInfo> list) async {
    final prefs = await SharedPreferences.getInstance();
    final rawList = list.map((v) => jsonEncode(v.toJson())).toList();
    await prefs.setStringList(_vegetablesKey, rawList);
    _cache = List<VegetableInfo>.from(list);
  }

  /// 查找菜品信息（优先已配置列表，其次内置默认，最后无图文字图标）
  static Future<VegetableInfo> findInfo(String name) async {
    final list = await getVegetables();
    for (final v in list) {
      if (v.name == name) return v;
    }
    return VegetableConfig.fallbackForName(name);
  }

  /// 查找映射表，便于列表页高频渲染
  static Future<Map<String, VegetableInfo>> getVegetableMap() async {
    final list = await getVegetables();
    return {for (final v in list) v.name: v};
  }

  /// 添加新菜品
  static Future<bool> addVegetable({
    required String name,
    String? imageBase64,
  }) async {
    final trimmed = name.trim();
    if (trimmed.isEmpty) return false;

    final list = await getVegetables();
    if (list.any((v) => v.name == trimmed)) {
      return false;
    }

    final builtIn = VegetableConfig.findBuiltIn(trimmed);
    final info = builtIn != null
        ? builtIn.copyWith(imageBase64: imageBase64)
        : VegetableInfo(
            name: trimmed,
            imageBase64: imageBase64,
          );

    list.add(info);
    await _saveVegetables(list);
    return true;
  }

  /// 更新菜品图片或名称
  static Future<bool> updateVegetable({
    required String oldName,
    String? newName,
    String? imageBase64,
    bool clearCustomImage = false,
  }) async {
    final list = await getVegetables();
    final index = list.indexWhere((v) => v.name == oldName);
    if (index == -1) return false;

    final targetName = (newName ?? oldName).trim();
    if (targetName.isEmpty) return false;
    if (targetName != oldName && list.any((v) => v.name == targetName)) {
      return false;
    }

    list[index] = list[index].copyWith(
      name: targetName,
      imageBase64: imageBase64,
      clearCustomImage: clearCustomImage,
    );
    await _saveVegetables(list);
    return true;
  }

  /// 获取首页可见的菜品列表（过滤掉已隐藏的过季菜品）
  static Future<List<VegetableInfo>> getVisibleVegetables() async {
    final all = await getVegetables();
    return all.where((v) => !v.hidden).toList();
  }

  /// 隐藏或显示菜品（过季菜品可隐藏，不影响历史数据，换季时可一键恢复显示）
  static Future<bool> setHidden(String name, bool hidden) async {
    final list = await getVegetables();
    final index = list.indexWhere((v) => v.name == name);
    if (index == -1) return false;
    list[index] = list[index].copyWith(hidden: hidden);
    await _saveVegetables(list);
    return true;
  }

  /// 删除菜品（仅从当前记账列表移除，不影响历史交易记录）
  static Future<bool> deleteVegetable(String name) async {
    final list = await getVegetables();
    final before = list.length;
    list.removeWhere((v) => v.name == name);
    if (list.length == before) return false;
    await _saveVegetables(list);
    return true;
  }

  /// 导入数据时自动补齐缺失的新菜品（无图片，自动用菜名作图标显示）
  static Future<int> ensureVegetablesExist(Iterable<String> names) async {
    final list = await getVegetables();
    final existing = list.map((v) => v.name).toSet();
    var added = 0;

    for (final raw in names) {
      final name = raw.trim();
      if (name.isEmpty || existing.contains(name)) continue;
      final builtIn = VegetableConfig.findBuiltIn(name);
      list.add(builtIn ?? VegetableInfo(name: name));
      existing.add(name);
      added++;
    }

    if (added > 0) {
      await _saveVegetables(list);
    }
    return added;
  }

  /// 恢复默认 5 种菜品（保留用户已添加的自定义菜品）
  static Future<void> restoreDefaults() async {
    final list = await getVegetables();
    final existing = list.map((v) => v.name).toSet();
    final merged = <VegetableInfo>[];

    for (final def in VegetableConfig.defaults) {
      if (existing.contains(def.name)) {
        merged.add(list.firstWhere((v) => v.name == def.name));
      } else {
        merged.add(def);
      }
    }
    for (final item in list) {
      if (!merged.any((v) => v.name == item.name)) {
        merged.add(item);
      }
    }

    await _saveVegetables(merged);
  }
}
