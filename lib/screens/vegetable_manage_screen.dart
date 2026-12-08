import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import '../models/vegetable.dart';
import '../services/sound_service.dart';
import '../services/vegetable_service.dart';
import '../widgets/vegetable_avatar.dart';

class VegetableManageScreen extends StatefulWidget {
  const VegetableManageScreen({super.key});

  @override
  State<VegetableManageScreen> createState() => _VegetableManageScreenState();
}

class _VegetableManageScreenState extends State<VegetableManageScreen> {
  final ImagePicker _picker = ImagePicker();
  List<VegetableInfo> _vegetables = [];
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _loadVegetables();
  }

  Future<void> _loadVegetables() async {
    final list = await VegetableService.getVegetables();
    if (!mounted) return;
    setState(() {
      _vegetables = list;
      _isLoading = false;
    });
  }

  Future<String?> _pickImageBase64() async {
    try {
      final file = await _picker.pickImage(
        source: ImageSource.gallery,
        maxWidth: 160,
        maxHeight: 160,
        imageQuality: 80,
      );
      if (file == null) return null;
      final bytes = await file.readAsBytes();
      return base64Encode(bytes);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('无法打开相册，请检查相册权限')),
        );
      }
      return null;
    }
  }

  Future<void> _showAddDialog() async {
    final visibleCount = _vegetables.where((v) => !v.hidden).length;
    if (visibleCount >= 9) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('首页九宫格已满 9 种，请先隐藏一种过季菜品再添加'),
          backgroundColor: Colors.orange,
        ),
      );
      return;
    }

    final nameController = TextEditingController();
    String? pickedBase64;
    String? errorText;

    final added = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            final previewName = nameController.text.trim().isEmpty
                ? '新菜'
                : nameController.text.trim();
            final previewVeg = VegetableInfo(
              name: previewName,
              imageBase64: pickedBase64,
            );

            return AlertDialog(
              title: const Text(
                '添加新菜品',
                style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
              ),
              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    VegetableAvatar(
                      vegetable: previewVeg,
                      size: 72,
                      borderColor: Colors.green,
                      borderWidth: 2.5,
                    ),
                    const SizedBox(height: 10),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        OutlinedButton.icon(
                          onPressed: () async {
                            final b64 = await _pickImageBase64();
                            if (b64 != null) {
                              setDialogState(() => pickedBase64 = b64);
                            }
                          },
                          icon: const Icon(Icons.photo_library_outlined, size: 20),
                          label: Text(
                            pickedBase64 == null ? '选图片（可不选）' : '更换图片',
                            style: const TextStyle(fontSize: 14),
                          ),
                        ),
                        if (pickedBase64 != null) ...[
                          const SizedBox(width: 8),
                          TextButton(
                            onPressed: () {
                              setDialogState(() => pickedBase64 = null);
                            },
                            child: const Text('用文字'),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 14),
                    TextField(
                      controller: nameController,
                      autofocus: true,
                      maxLength: 8,
                      style: const TextStyle(fontSize: 20),
                      decoration: InputDecoration(
                        labelText: '菜品名称',
                        hintText: '例如：西红柿、黄瓜',
                        errorText: errorText,
                        border: const OutlineInputBorder(),
                      ),
                      onChanged: (_) {
                        setDialogState(() => errorText = null);
                      },
                    ),
                    Text(
                      '不选图片时，会自动用菜名作为彩色圆形图标',
                      style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
                    ),
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(dialogContext, false),
                  child: const Text('取消', style: TextStyle(fontSize: 17)),
                ),
                ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.green,
                    foregroundColor: Colors.white,
                  ),
                  onPressed: () async {
                    final name = nameController.text.trim();
                    if (name.isEmpty) {
                      setDialogState(() => errorText = '请输入菜品名称');
                      return;
                    }
                    final ok = await VegetableService.addVegetable(
                      name: name,
                      imageBase64: pickedBase64,
                    );
                    if (!ok) {
                      setDialogState(() => errorText = '“$name”已存在，请换个名字');
                      return;
                    }
                    if (dialogContext.mounted) {
                      Navigator.pop(dialogContext, true);
                    }
                  },
                  child: const Text('确定添加', style: TextStyle(fontSize: 17)),
                ),
              ],
            );
          },
        );
      },
    );

    nameController.dispose();

    if (added == true) {
      SoundService.playSuccess();
      await _loadVegetables();
    }
  }

  Future<void> _toggleHidden(VegetableInfo veg) async {
    SoundService.playKeyClick();
    final nextHidden = !veg.hidden;
    if (!nextHidden) {
      final visibleCount = _vegetables.where((v) => !v.hidden).length;
      if (visibleCount >= 9) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('首页九宫格最多显示 9 种菜品，请先隐藏一种过季菜品'),
            backgroundColor: Colors.orange,
          ),
        );
        return;
      }
    }
    await VegetableService.setHidden(veg.name, nextHidden);
    await _loadVegetables();
  }

  Future<void> _changeImage(VegetableInfo veg) async {
    final b64 = await _pickImageBase64();
    if (b64 == null) return;
    await VegetableService.updateVegetable(
      oldName: veg.name,
      imageBase64: b64,
    );
    SoundService.playKeyClick();
    await _loadVegetables();
  }

  Future<void> _confirmDelete(VegetableInfo veg) async {
    SoundService.playDelete();
    if (_vegetables.length <= 1) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('至少保留一种菜品')),
      );
      return;
    }

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text(
          '删除菜品',
          style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
        ),
        content: Text(
          '确定从首页移除「${veg.name}」吗？\n\n放心：历史账目记录不会丢失，仍可在总收入和导出中查看。',
          style: const TextStyle(fontSize: 16),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('取消', style: TextStyle(fontSize: 17)),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            style: TextButton.styleFrom(foregroundColor: Colors.red),
            child: const Text('移除', style: TextStyle(fontSize: 17)),
          ),
        ],
      ),
    );

    if (confirmed == true) {
      SoundService.playDelete();
      await VegetableService.deleteVegetable(veg.name);
      await _loadVegetables();
    }
  }

  Future<void> _restoreDefaults() async {
    SoundService.playKeyClick();
    await VegetableService.restoreDefaults();
    await _loadVegetables();
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('已恢复默认 5 种菜品'),
        backgroundColor: Colors.green,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final missingBuiltIn = VegetableConfig.defaults.any(
      (def) => !_vegetables.any((v) => v.name == def.name),
    );

    return Scaffold(
      appBar: AppBar(
        title: const Text(
          '管理菜品',
          style: TextStyle(fontWeight: FontWeight.bold, fontSize: 22),
        ),
        centerTitle: true,
        backgroundColor: Colors.green,
        foregroundColor: Colors.white,
        actions: [
          if (missingBuiltIn)
            TextButton(
              onPressed: _restoreDefaults,
              child: const Text(
                '恢复默认',
                style: TextStyle(color: Colors.white, fontSize: 15),
              ),
            ),
        ],
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : Column(
              children: [
                Expanded(
                  child: ListView.separated(
                    padding: const EdgeInsets.all(16),
                    itemCount: _vegetables.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 10),
                    itemBuilder: (context, index) {
                      final veg = _vegetables[index];
                      return Opacity(
                        opacity: veg.hidden ? 0.58 : 1.0,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 10,
                          ),
                          decoration: BoxDecoration(
                            color: veg.hidden
                                ? Colors.grey.shade100
                                : Colors.white,
                            borderRadius: BorderRadius.circular(14),
                            boxShadow: [
                              BoxShadow(
                                color: Colors.black.withOpacity(0.06),
                                blurRadius: 6,
                                offset: const Offset(0, 2),
                              ),
                            ],
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Row(
                                children: [
                                  VegetableAvatar(
                                    vegetable: veg,
                                    size: 46,
                                    borderColor: veg.hidden
                                        ? Colors.grey.shade400
                                        : Colors.green.shade300,
                                    borderWidth: 2,
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          veg.name,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                            fontSize: 19,
                                            fontWeight: FontWeight.bold,
                                            color: veg.hidden
                                                ? Colors.grey.shade700
                                                : Colors.black87,
                                          ),
                                        ),
                                        const SizedBox(height: 2),
                                        Text(
                                          veg.hidden
                                              ? '已隐藏（过季）'
                                              : (veg.hasCustomImage
                                                  ? '自定义图片'
                                                  : (veg.assetPath != null
                                                      ? '内置图片'
                                                      : '文字图标')),
                                          style: TextStyle(
                                            fontSize: 13,
                                            color: veg.hidden
                                                ? Colors.orange.shade800
                                                : Colors.grey.shade600,
                                            fontWeight: veg.hidden
                                                ? FontWeight.w600
                                                : FontWeight.normal,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 10),
                              Row(
                                children: [
                                  Expanded(
                                    child: TextButton.icon(
                                      onPressed: () => _toggleHidden(veg),
                                      icon: Icon(
                                        veg.hidden
                                            ? Icons.visibility_outlined
                                            : Icons.visibility_off_outlined,
                                        size: 18,
                                      ),
                                      label: FittedBox(
                                        fit: BoxFit.scaleDown,
                                        child: Text(
                                          veg.hidden ? '显示' : '隐藏',
                                          style: const TextStyle(fontSize: 14),
                                        ),
                                      ),
                                      style: TextButton.styleFrom(
                                        foregroundColor: veg.hidden
                                            ? Colors.green.shade700
                                            : Colors.orange.shade800,
                                        backgroundColor: veg.hidden
                                            ? Colors.green.shade50
                                            : Colors.orange.shade50,
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 8,
                                          vertical: 8,
                                        ),
                                        minimumSize: Size.zero,
                                        shape: RoundedRectangleBorder(
                                          borderRadius:
                                              BorderRadius.circular(10),
                                        ),
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: TextButton.icon(
                                      onPressed: () => _changeImage(veg),
                                      icon: Icon(
                                        Icons.photo_outlined,
                                        size: 18,
                                        color: Colors.green.shade700,
                                      ),
                                      label: const FittedBox(
                                        fit: BoxFit.scaleDown,
                                        child: Text(
                                          '换图',
                                          style: TextStyle(fontSize: 14),
                                        ),
                                      ),
                                      style: TextButton.styleFrom(
                                        foregroundColor: Colors.green.shade700,
                                        backgroundColor: Colors.green.shade50,
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 8,
                                          vertical: 8,
                                        ),
                                        minimumSize: Size.zero,
                                        shape: RoundedRectangleBorder(
                                          borderRadius:
                                              BorderRadius.circular(10),
                                        ),
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: TextButton.icon(
                                      onPressed: () => _confirmDelete(veg),
                                      icon: Icon(
                                        Icons.delete_outline,
                                        size: 18,
                                        color: Colors.red.shade400,
                                      ),
                                      label: const FittedBox(
                                        fit: BoxFit.scaleDown,
                                        child: Text(
                                          '删除',
                                          style: TextStyle(fontSize: 14),
                                        ),
                                      ),
                                      style: TextButton.styleFrom(
                                        foregroundColor: Colors.red.shade600,
                                        backgroundColor: Colors.red.shade50,
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 8,
                                          vertical: 8,
                                        ),
                                        minimumSize: Size.zero,
                                        shape: RoundedRectangleBorder(
                                          borderRadius:
                                              BorderRadius.circular(10),
                                        ),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                ),
                SafeArea(
                  top: false,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                    child: SizedBox(
                      width: double.infinity,
                      child: ElevatedButton.icon(
                        onPressed: _showAddDialog,
                        icon: const Icon(Icons.add_circle_outline, size: 26),
                        label: const Text(
                          '添加新菜品',
                          style: TextStyle(
                            fontSize: 20,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: Colors.green,
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(vertical: 16),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
    );
  }
}
