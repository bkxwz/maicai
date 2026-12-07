import 'package:flutter/material.dart';
import '../models/record.dart';
import '../models/vegetable.dart';
import '../services/export_service.dart';
import '../services/sound_service.dart';
import '../services/storage_service.dart';
import '../utils/format.dart';
import '../widgets/numpad.dart';
import 'history_screen.dart';
import 'import_screen.dart';
import 'vegetable_detail.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> with WidgetsBindingObserver {
  String _selectedVegetable = '';
  String _inputValue = '0';
  DateTime _activeDate = DateTime.now();
  String _lastTodayKey = formatDateKey(DateTime.now());
  DailyRecord? _dayRecord;
  bool _isLoading = true;
  bool _isSaving = false;

  bool get _isViewingToday =>
      formatDateKey(_activeDate) == formatDateKey(DateTime.now());

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _loadDayRecord();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      final nowKey = formatDateKey(DateTime.now());
      if (nowKey != _lastTodayKey) {
        _lastTodayKey = nowKey;
        _activeDate = DateTime.now();
        _loadDayRecord();
      }
    }
  }

  Future<void> _loadDayRecord() async {
    final dateKey = formatDateKey(_activeDate);
    final record = await StorageService.getRecordByDate(dateKey);
    if (!mounted) return;
    setState(() {
      _dayRecord = record ?? DailyRecord(date: dateKey);
      _isLoading = false;
    });
  }

  String get _formattedActiveDate {
    final weekdays = ['周日', '周一', '周二', '周三', '周四', '周五', '周六'];
    final weekday = weekdays[_activeDate.weekday % 7];
    final now = DateTime.now();
    if (_activeDate.year != now.year) {
      return '${_activeDate.year}年${_activeDate.month}月${_activeDate.day}日 $weekday';
    }
    return '${_activeDate.month}月${_activeDate.day}日 $weekday';
  }

  double _getVegetableAmount(String name) {
    if (_dayRecord == null) return 0;
    return _dayRecord!.getVegetableAmount(name);
  }

  void _onKeyTap(String key) {
    SoundService.playKeyClick();
    setState(() {
      if (key == '.') {
        if (_inputValue.contains('.')) return;
        _inputValue = _inputValue == '0' ? '0.' : '$_inputValue.';
        return;
      }

      if (_inputValue == '0') {
        _inputValue = key;
      } else if (_inputValue.contains('.')) {
        final parts = _inputValue.split('.');
        if (parts[1].length < 2 && _inputValue.length < 8) {
          _inputValue += key;
        }
      } else if (_inputValue.length < 6) {
        _inputValue += key;
      }
    });
  }

  void _onBackspace() {
    SoundService.playKeyClick();
    setState(() {
      if (_inputValue.length <= 1) {
        _inputValue = '0';
      } else {
        _inputValue = _inputValue.substring(0, _inputValue.length - 1);
      }
    });
  }

  void _onClear() {
    SoundService.playKeyClick();
    setState(() {
      _inputValue = '0';
    });
  }

  void _onConfirm() {
    if (_isSaving) return;

    if (_selectedVegetable.isEmpty) {
      SoundService.playError();
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(
            content: Row(
              children: [
                Icon(Icons.warning, color: Colors.white),
                SizedBox(width: 8),
                Expanded(
                  child: Text('请先点选一种菜品再记账！', style: TextStyle(fontSize: 16)),
                ),
              ],
            ),
            backgroundColor: Colors.orange,
            duration: Duration(seconds: 2),
          ),
        );
      return;
    }

    final amount = double.tryParse(_inputValue) ?? 0;
    if (amount <= 0) {
      SoundService.playError();
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(
            content: Text('请输入大于 0 的金额', style: TextStyle(fontSize: 16)),
            backgroundColor: Colors.orange,
            duration: Duration(seconds: 1),
          ),
        );
      return;
    }

    SoundService.playConfirm();
    _saveAmount(_selectedVegetable, amount);
  }

  Future<void> _saveAmount(String vegetable, double amount) async {
    setState(() => _isSaving = true);
    try {
      final dateKey = formatDateKey(_activeDate);
      final transaction = Transaction(
        date: dateKey,
        vegetable: vegetable,
        amount: amount,
      );

      await StorageService.addTransaction(transaction);
      await _loadDayRecord();

      SoundService.playSuccess();

      if (!mounted) return;
      setState(() {
        _inputValue = '0';
        _selectedVegetable = '';
      });

      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text(
              '✓ $vegetable +${formatAmount(amount)} 元',
              style: const TextStyle(fontSize: 18),
            ),
            backgroundColor: Colors.green,
            duration: const Duration(seconds: 3),
            action: SnackBarAction(
              label: '撤销',
              textColor: Colors.yellow.shade200,
              onPressed: () async {
                await StorageService.deleteTransaction(transaction.id);
                await _loadDayRecord();
                if (!mounted) return;
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text(
                      '已撤销：$vegetable ${formatAmount(amount)} 元',
                      style: const TextStyle(fontSize: 16),
                    ),
                    backgroundColor: Colors.orange,
                    duration: const Duration(seconds: 2),
                  ),
                );
              },
            ),
          ),
        );
    } finally {
      if (mounted) {
        setState(() => _isSaving = false);
      }
    }
  }

  void _selectVegetable(String name) {
    SoundService.playKeyClick();
    setState(() {
      _selectedVegetable = name;
    });
  }

  Future<void> _pickActiveDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _activeDate,
      firstDate: DateTime(2020),
      lastDate: DateTime.now(),
      locale: const Locale('zh', 'CN'),
    );
    if (picked != null) {
      setState(() {
        _activeDate = picked;
      });
      await _loadDayRecord();
    }
  }

  void _resetToToday() {
    setState(() {
      _activeDate = DateTime.now();
    });
    _loadDayRecord();
  }

  Future<void> _navigateToDetail(String vegetable) async {
    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => VegetableDetailScreen(vegetable: vegetable),
      ),
    );
    await _loadDayRecord();
  }

  Future<void> _navigateToHistory() async {
    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (context) => const HistoryScreen()),
    );
    await _loadDayRecord();
  }

  Future<void> _navigateToImport() async {
    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (context) => const ImportScreen()),
    );
    await _loadDayRecord();
  }

  Future<void> _showBackupSheet() async {
    await showModalBottomSheet<void>(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (sheetContext) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 12),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 8),
                  child: Text(
                    '数据备份与导入',
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                  ),
                ),
                const Divider(),
                ListTile(
                  leading: const Icon(Icons.copy, color: Colors.green),
                  title: const Text('复制备份文本（推荐）', style: TextStyle(fontSize: 16)),
                  subtitle: const Text('复制后可发微信保存，或在新手机一键导入'),
                  onTap: () async {
                    Navigator.pop(sheetContext);
                    try {
                      final count = await ExportService.copyJsonToClipboard();
                      if (!mounted) return;
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text('✓ 已复制 $count 条记录到剪贴板'),
                          backgroundColor: Colors.green,
                        ),
                      );
                    } catch (e) {
                      if (!mounted) return;
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(content: Text('备份失败：$e')),
                      );
                    }
                  },
                ),
                ListTile(
                  leading: const Icon(Icons.share, color: Colors.green),
                  title: const Text('分享备份文件（JSON）', style: TextStyle(fontSize: 16)),
                  subtitle: const Text('发送完整数据文件给家人或存档'),
                  onTap: () async {
                    Navigator.pop(sheetContext);
                    try {
                      await ExportService.shareJson();
                    } catch (e) {
                      if (!mounted) return;
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(content: Text('分享失败：$e')),
                      );
                    }
                  },
                ),
                ListTile(
                  leading: const Icon(Icons.table_chart, color: Colors.green),
                  title: const Text('导出表格（CSV）', style: TextStyle(fontSize: 16)),
                  subtitle: const Text('可用 Excel / WPS 打开查看每日汇总'),
                  onTap: () async {
                    Navigator.pop(sheetContext);
                    try {
                      await ExportService.exportAndShareCsv();
                    } catch (e) {
                      if (!mounted) return;
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(content: Text('导出失败：$e')),
                      );
                    }
                  },
                ),
                ListTile(
                  leading: const Icon(Icons.download, color: Colors.blue),
                  title: const Text('导入备份数据', style: TextStyle(fontSize: 16)),
                  subtitle: const Text('从剪贴板或粘贴 JSON 恢复数据'),
                  onTap: () {
                    Navigator.pop(sheetContext);
                    _navigateToImport();
                  },
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Future<void> _showDayTransactionsSheet() async {
    final dateKey = formatDateKey(_activeDate);
    final transactions = await StorageService.getTransactionsByDate(dateKey);
    if (!mounted) return;

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (sheetContext) {
        var list = List<Transaction>.from(transactions);
        return StatefulBuilder(
          builder: (context, setSheetState) {
            return SafeArea(
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  maxHeight: MediaQuery.of(context).size.height * 0.65,
                ),
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            '$_formattedActiveDate 明细',
                            style: const TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          IconButton(
                            onPressed: () => Navigator.pop(sheetContext),
                            icon: const Icon(Icons.close),
                          ),
                        ],
                      ),
                      const Divider(),
                      if (list.isEmpty)
                        const Padding(
                          padding: EdgeInsets.symmetric(vertical: 28),
                          child: Text('当天暂无记账记录', style: TextStyle(fontSize: 16)),
                        )
                      else
                        Flexible(
                          child: ListView.separated(
                            shrinkWrap: true,
                            itemCount: list.length,
                            separatorBuilder: (_, __) =>
                                const Divider(height: 1),
                            itemBuilder: (context, index) {
                              final t = list[index];
                              final time = DateTime.fromMillisecondsSinceEpoch(
                                t.timestamp,
                              );
                              final timeStr =
                                  '${time.hour.toString().padLeft(2, '0')}:${time.minute.toString().padLeft(2, '0')}';
                              return ListTile(
                                leading: CircleAvatar(
                                  backgroundImage: AssetImage(
                                    VegetableConfig.getAssetPath(t.vegetable),
                                  ),
                                ),
                                title: Text(
                                  '${t.vegetable}  ${formatAmount(t.amount)} 元',
                                  style: const TextStyle(
                                    fontSize: 17,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                                subtitle: Text(timeStr),
                                trailing: IconButton(
                                  icon: Icon(
                                    Icons.delete_outline,
                                    color: Colors.red.shade400,
                                  ),
                                  onPressed: () async {
                                    SoundService.playDelete();
                                    await StorageService.deleteTransaction(
                                      t.id,
                                    );
                                    if (!context.mounted) return;
                                    setSheetState(() {
                                      list.removeWhere((e) => e.id == t.id);
                                    });
                                    await _loadDayRecord();
                                  },
                                ),
                              );
                            },
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            );
          },
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return const Scaffold(
        body: Center(child: CircularProgressIndicator()),
      );
    }

    final total = _dayRecord?.total ?? 0;
    final firstRow = VegetableConfig.all.take(3).toList();
    final secondRow = VegetableConfig.all.skip(3).toList();

    return Scaffold(
      backgroundColor: Colors.grey.shade100,
      body: SafeArea(
        child: Column(
          children: [
            // 顶部导航 + 日期 + 当日合计
            Container(
              width: double.infinity,
              padding: const EdgeInsets.fromLTRB(14, 8, 14, 10),
              color: Colors.green,
              child: Column(
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text(
                        '瓜菜宝',
                        style: TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.bold,
                          color: Colors.white,
                        ),
                      ),
                      Row(
                        children: [
                          _buildTopBarItem(
                            Icons.cloud_sync_outlined,
                            '备份',
                            _showBackupSheet,
                          ),
                          const SizedBox(width: 14),
                          _buildTopBarItem(
                            Icons.analytics_outlined,
                            '总收入',
                            _navigateToHistory,
                          ),
                        ],
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      InkWell(
                        onTap: _pickActiveDate,
                        borderRadius: BorderRadius.circular(12),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 5,
                          ),
                          decoration: BoxDecoration(
                            color: _isViewingToday
                                ? Colors.white.withOpacity(0.18)
                                : Colors.amber.shade700,
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(
                                Icons.calendar_today,
                                size: 15,
                                color: Colors.white,
                              ),
                              const SizedBox(width: 5),
                              Text(
                                _isViewingToday
                                    ? _formattedActiveDate
                                    : '补记 $_formattedActiveDate',
                                style: const TextStyle(
                                  fontSize: 14,
                                  color: Colors.white,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      if (!_isViewingToday)
                        TextButton(
                          onPressed: _resetToToday,
                          style: TextButton.styleFrom(
                            foregroundColor: Colors.yellow.shade200,
                            padding: const EdgeInsets.symmetric(horizontal: 6),
                            minimumSize: Size.zero,
                            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          ),
                          child: const Text(
                            '回今天',
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                      GestureDetector(
                        onTap: _showDayTransactionsSheet,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 6,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(16),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                '${_isViewingToday ? '今日' : '当日'} ${formatAmount(total)} 元',
                                style: const TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.w900,
                                  color: Colors.green,
                                ),
                              ),
                              const SizedBox(width: 2),
                              const Icon(
                                Icons.chevron_right,
                                size: 18,
                                color: Colors.green,
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),

            // 5 个菜品：3 + 2 大卡片布局，大字号易点击
            Container(
              padding: const EdgeInsets.fromLTRB(10, 8, 10, 6),
              color: Colors.grey.shade100,
              child: Column(
                children: [
                  Row(
                    children: firstRow
                        .map((v) => _buildVegetableCard(v))
                        .toList(),
                  ),
                  const SizedBox(height: 6),
                  Row(
                    children: secondRow
                        .map((v) => _buildVegetableCard(v))
                        .toList(),
                  ),
                ],
              ),
            ),

            // 当前输入金额显示栏
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              color: Colors.white,
              child: Row(
                children: [
                  Expanded(
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Text(
                          _selectedVegetable.isEmpty
                              ? '请先选菜：'
                              : '$_selectedVegetable：',
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                            color: _selectedVegetable.isEmpty
                                ? Colors.grey.shade600
                                : Colors.black87,
                          ),
                        ),
                        const SizedBox(width: 6),
                        Container(
                          constraints: const BoxConstraints(minWidth: 110),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 5,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.green.shade50,
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(color: Colors.green, width: 2),
                          ),
                          child: Text(
                            '$_inputValue 元',
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              fontSize: 22,
                              fontWeight: FontWeight.w900,
                              color: Colors.green,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (_selectedVegetable.isNotEmpty)
                    TextButton(
                      onPressed: () => _navigateToDetail(_selectedVegetable),
                      style: TextButton.styleFrom(
                        foregroundColor: Colors.blue.shade700,
                        backgroundColor: Colors.blue.shade50,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 6,
                        ),
                        minimumSize: Size.zero,
                      ),
                      child: const Text(
                        '查明细',
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                ],
              ),
            ),

            // 自适应大号数字键盘
            Expanded(
              child: NumPad(
                onKeyTap: _onKeyTap,
                onBackspace: _onBackspace,
                onClear: _onClear,
                onConfirm: _onConfirm,
                isSubmitting: _isSaving,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildTopBarItem(IconData icon, String label, VoidCallback onTap) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, color: Colors.white, size: 22),
            const SizedBox(width: 4),
            Text(
              label,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 15,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildVegetableCard(VegetableInfo veg) {
    final amount = _getVegetableAmount(veg.name);
    final isSelected = _selectedVegetable == veg.name;

    return Expanded(
      child: GestureDetector(
        onTap: () => _selectVegetable(veg.name),
        onLongPress: () => _navigateToDetail(veg.name),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          margin: const EdgeInsets.symmetric(horizontal: 3),
          padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 6),
          decoration: BoxDecoration(
            color: isSelected ? Colors.green.shade50 : Colors.white,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: isSelected ? Colors.green : Colors.grey.shade300,
              width: isSelected ? 2.5 : 1,
            ),
            boxShadow: [
              BoxShadow(
                color: isSelected
                    ? Colors.green.withOpacity(0.18)
                    : Colors.black.withOpacity(0.05),
                blurRadius: 4,
                offset: const Offset(0, 1),
              ),
            ],
          ),
          child: Row(
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: isSelected ? Colors.green : Colors.grey.shade300,
                    width: 2,
                  ),
                ),
                child: ClipOval(
                  child: Container(
                    color: Colors.white,
                    alignment: Alignment.center,
                    child: Image.asset(
                      veg.assetPath,
                      width: 34,
                      height: 34,
                      fit: BoxFit.cover,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 5),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      veg.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.bold,
                        color: isSelected
                            ? Colors.green.shade800
                            : Colors.black87,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 5,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: isSelected ? Colors.green : Colors.grey.shade100,
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: Text(
                          '${formatAmount(amount)}元',
                          maxLines: 1,
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w900,
                            color: isSelected ? Colors.white : Colors.black87,
                          ),
                        ),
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
