import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import '../models/vegetable.dart';

/// 菜品圆形图标：优先自定义图片 → 内置图片 → 菜名文字彩色圆形图标
class VegetableAvatar extends StatelessWidget {
  final VegetableInfo vegetable;
  final double size;
  final Color borderColor;
  final double borderWidth;

  const VegetableAvatar({
    super.key,
    required this.vegetable,
    this.size = 40,
    this.borderColor = const Color(0xFFE0E0E0),
    this.borderWidth = 1.5,
  });

  static const _palette = [
    Color(0xFF2E7D32), // 绿
    Color(0xFF00838F), // 青
    Color(0xFFEF6C00), // 橙
    Color(0xFF1565C0), // 蓝
    Color(0xFF6A1B9A), // 紫
    Color(0xFFC62828), // 红
    Color(0xFF558B2F), // 橄榄绿
  ];

  Color _colorForName(String name) {
    var hash = 0;
    for (final code in name.codeUnits) {
      hash = (hash * 31 + code) & 0x7fffffff;
    }
    return _palette[hash % _palette.length];
  }

  Uint8List? _tryDecodeBase64(String? raw) {
    if (raw == null || raw.trim().isEmpty) return null;
    try {
      return base64Decode(raw);
    } catch (_) {
      return null;
    }
  }

  @override
  Widget build(BuildContext context) {
    final innerSize = (size - borderWidth * 2).clamp(16.0, size);
    final customBytes = _tryDecodeBase64(vegetable.imageBase64);
    final assetPath = vegetable.assetPath;

    Widget content;
    if (customBytes != null) {
      content = Image.memory(
        customBytes,
        width: innerSize,
        height: innerSize,
        fit: BoxFit.cover,
        errorBuilder: (_, __, ___) => _buildTextBadge(innerSize),
      );
    } else if (assetPath != null) {
      content = Container(
        color: Colors.white,
        alignment: Alignment.center,
        child: Image.asset(
          assetPath,
          width: innerSize,
          height: innerSize,
          fit: BoxFit.cover,
          errorBuilder: (_, __, ___) => _buildTextBadge(innerSize),
        ),
      );
    } else {
      content = _buildTextBadge(innerSize);
    }

    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        border: Border.all(color: borderColor, width: borderWidth),
      ),
      child: ClipOval(child: content),
    );
  }

  Widget _buildTextBadge(double innerSize) {
    final name = vegetable.name.trim();
    final label = name.length <= 3 ? name : name.substring(0, 2);
    final bg = _colorForName(name);

    return Container(
      width: innerSize,
      height: innerSize,
      color: bg,
      padding: const EdgeInsets.all(4),
      alignment: Alignment.center,
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Text(
          label.isEmpty ? '菜' : label,
          style: TextStyle(
            color: Colors.white,
            fontWeight: FontWeight.bold,
            fontSize: innerSize * 0.42,
          ),
        ),
      ),
    );
  }
}
