import 'dart:convert';
import 'dart:io';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../services/storage_service.dart';

class ImportScreen extends StatefulWidget {
  const ImportScreen({super.key});

  @override
  State<ImportScreen> createState() => _ImportScreenState();
}

class _ImportScreenState extends State<ImportScreen> {
  final TextEditingController _textController = TextEditingController();
  String _status = '';
  bool _isSuccess = false;
  bool _isLoading = false;

  @override
  void dispose() {
    _textController.dispose();
    super.dispose();
  }

  Future<void> _importFromJson(String jsonStr) async {
    final trimmed = jsonStr.trim();
    if (trimmed.isEmpty) {
      setState(() {
        _isSuccess = false;
        _status = '✗ 内容为空，请先复制、选择文件或粘贴备份数据';
      });
      return;
    }

    setState(() {
      _isLoading = true;
      _status = '正在导入...';
    });

    try {
      final decoded = jsonDecode(trimmed);
      if (decoded is! List) {
        throw const FormatException('数据必须是 JSON 数组格式');
      }

      final result = await StorageService.importFromJson(decoded);
      if (!mounted) return;

      final parts = <String>['新增 ${result.importedCount} 条'];
      if (result.addedVegetableCount > 0) {
        parts.add('自动补齐 ${result.addedVegetableCount} 种新菜品');
      }
      if (result.skippedDuplicateCount > 0) {
        parts.add('跳过重复 ${result.skippedDuplicateCount} 条');
      }
      if (result.skippedInvalidCount > 0) {
        parts.add('忽略无效 ${result.skippedInvalidCount} 条');
      }

      setState(() {
        _isLoading = false;
        _isSuccess = result.importedCount > 0 || result.skippedDuplicateCount > 0;
        _status = _isSuccess
            ? '✓ 导入完成：${parts.join('，')}'
            : '✗ 没有可导入的有效记录（${parts.join('，')}）';
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _isSuccess = false;
        _status = '✗ 导入失败：JSON 格式错误\n$e';
      });
    }
  }

  Future<void> _importFromClipboard() async {
    try {
      final data = await Clipboard.getData(Clipboard.kTextPlain);
      final text = data?.text ?? '';
      if (text.trim().isEmpty) {
        if (!mounted) return;
        setState(() {
          _isSuccess = false;
          _status = '✗ 剪贴板为空，请先在旧设备点击“复制备份文本”';
        });
        return;
      }
      await _importFromJson(text);
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _isSuccess = false;
        _status = '✗ 无法读取剪贴板，请使用“选择文件”或“手动粘贴”';
      });
    }
  }

  Future<void> _importFromFile() async {
    try {
      final picked = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: const ['json', 'txt'],
        withData: true,
      );
      if (picked == null || picked.files.isEmpty) return;

      final file = picked.files.first;
      String content;
      if (file.bytes != null) {
        content = utf8.decode(file.bytes!, allowMalformed: true);
      } else if (!kIsWeb && file.path != null) {
        content = await File(file.path!).readAsString(encoding: utf8);
      } else {
        throw Exception('无法读取所选文件内容');
      }
      // 去除可能存在的 UTF-8 BOM
      if (content.startsWith('\uFEFF')) {
        content = content.substring(1);
      }
      await _importFromJson(content);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isSuccess = false;
        _status = '✗ 读取文件失败：$e';
      });
    }
  }

  void _showPasteDialog() {
    _textController.clear();
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text(
          '粘贴 JSON 数据',
          style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
        ),
        content: TextField(
          controller: _textController,
          maxLines: 10,
          decoration: const InputDecoration(
            hintText: '在此粘贴备份的 JSON 数据...',
            border: OutlineInputBorder(),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('取消', style: TextStyle(fontSize: 16)),
          ),
          TextButton(
            onPressed: () {
              final text = _textController.text;
              Navigator.pop(context);
              _importFromJson(text);
            },
            style: TextButton.styleFrom(foregroundColor: Colors.green),
            child: const Text('导入', style: TextStyle(fontSize: 16)),
          ),
        ],
      ),
    );
  }

  void _showSampleFormat() {
    final nowTs = DateTime.now().millisecondsSinceEpoch;
    final sample = [
      {
        'date': '2026-03-27',
        'vegetable': '豆角',
        'amount': 12.5,
        'timestamp': nowTs,
      },
      {
        'date': '2026-03-27',
        'vegetable': '菜心',
        'amount': 8,
        'timestamp': nowTs + 1,
      },
    ];

    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text(
          'JSON 格式示例',
          style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
        ),
        content: SingleChildScrollView(
          child: Text(
            const JsonEncoder.withIndent('  ').convert(sample),
            style: const TextStyle(fontFamily: 'monospace', fontSize: 12),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('知道了', style: TextStyle(fontSize: 16)),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text(
          '导入数据',
          style: TextStyle(fontWeight: FontWeight.bold, fontSize: 22),
        ),
        centerTitle: true,
        backgroundColor: Colors.green,
        foregroundColor: Colors.white,
      ),
      body: SafeArea(
        top: false,
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              '从其他设备导入卖菜记录',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 8),
            Text(
              '支持自动去重、格式校验与新菜品自动识别',
              style: TextStyle(fontSize: 14, color: Colors.grey.shade600),
            ),
            const SizedBox(height: 22),

            // 方式 1：一键读取剪贴板
            ElevatedButton.icon(
              onPressed: _isLoading ? null : _importFromClipboard,
              icon: const Icon(Icons.assignment_returned, size: 26),
              label: const Text('一键从剪贴板导入', style: TextStyle(fontSize: 18)),
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.green,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 17),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
            ),
            const SizedBox(height: 12),

            // 方式 2：从文件选择导入
            ElevatedButton.icon(
              onPressed: _isLoading ? null : _importFromFile,
              icon: const Icon(Icons.folder_open_rounded, size: 26),
              label: const Text('选择 JSON 文件导入', style: TextStyle(fontSize: 18)),
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.blue.shade600,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 17),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
            ),
            const SizedBox(height: 12),

            // 方式 3：手动粘贴 JSON
            OutlinedButton.icon(
              onPressed: _isLoading ? null : _showPasteDialog,
              icon: const Icon(Icons.content_paste, size: 22),
              label: const Text('手动粘贴 JSON 导入', style: TextStyle(fontSize: 16)),
              style: OutlinedButton.styleFrom(
                foregroundColor: Colors.green.shade700,
                side: const BorderSide(color: Colors.green, width: 1.5),
                padding: const EdgeInsets.symmetric(vertical: 15),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
            ),
            const SizedBox(height: 10),

            // 查看格式示例
            TextButton.icon(
              onPressed: _showSampleFormat,
              icon: const Icon(Icons.help_outline, size: 20),
              label: const Text('查看 JSON 格式示例', style: TextStyle(fontSize: 15)),
              style: TextButton.styleFrom(
                foregroundColor: Colors.grey.shade700,
              ),
            ),

            const SizedBox(height: 18),

            // 状态显示
            if (_isLoading)
              const Center(child: CircularProgressIndicator())
            else if (_status.isNotEmpty)
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: _isSuccess ? Colors.green.shade50 : Colors.red.shade50,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: _isSuccess ? Colors.green : Colors.red,
                  ),
                ),
                child: Text(
                  _status,
                  style: TextStyle(
                    fontSize: 16,
                    color: _isSuccess
                        ? Colors.green.shade800
                        : Colors.red.shade700,
                  ),
                  textAlign: TextAlign.center,
                ),
              ),

            const SizedBox(height: 16),

            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.blue.shade50,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Row(
                children: [
                  Icon(Icons.info, color: Colors.blue.shade700, size: 20),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      '提示：保存到手机「下载/瓜菜宝」或微信里收到的 .json 备份文件，均可直接用“选择 JSON 文件导入”；文本备份可直接“一键从剪贴板导入”。',
                      style: TextStyle(fontSize: 13, color: Colors.blue.shade700),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
      ),
    );
  }
}
