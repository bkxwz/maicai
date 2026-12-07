import 'package:flutter/material.dart';
import '../models/record.dart';
import '../models/vegetable.dart';
import '../services/sound_service.dart';
import '../services/storage_service.dart';
import '../services/vegetable_service.dart';
import '../utils/format.dart';
import '../utils/lunar_helper.dart';
import '../widgets/vegetable_avatar.dart';

enum _DateRangeMode { thisMonth, lastWeek, lastMonth, custom }

class VegetableDetailScreen extends StatefulWidget {
  final String vegetable;

  const VegetableDetailScreen({super.key, required this.vegetable});

  @override
  State<VegetableDetailScreen> createState() => _VegetableDetailScreenState();
}

class _VegetableDetailScreenState extends State<VegetableDetailScreen> {
  _DateRangeMode _mode = _DateRangeMode.thisMonth;
  DateTime _startDate = DateTime.now();
  DateTime _endDate = DateTime.now();
  List<Transaction> _transactions = [];
  List<VegetableInfo> _allVegetables = [];
  VegetableInfo? _vegetableInfo;
  double _total = 0;
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _initThisMonth();
    _loadData();
  }

  void _initThisMonth() {
    final now = DateTime.now();
    _startDate = DateTime(now.year, now.month, 1);
    _endDate = now;
  }

  Future<void> _loadData() async {
    setState(() => _isLoading = true);

    final vegInfo = await VegetableService.findInfo(widget.vegetable);
    final allVegs = await VegetableService.getVegetables();
    final transactions = await StorageService.getTransactionsByVegetableAndRange(
      widget.vegetable,
      _startDate,
      _endDate,
    );

    var totalCents = 0;
    for (final t in transactions) {
      totalCents += amountToCents(t.amount);
    }

    if (!mounted) return;
    setState(() {
      _vegetableInfo = vegInfo;
      _allVegetables = allVegs;
      _transactions = transactions;
      _total = centsToAmount(totalCents);
      _isLoading = false;
    });
  }

  void _switchToThisMonth() {
    setState(() {
      _mode = _DateRangeMode.thisMonth;
      _initThisMonth();
    });
    _loadData();
  }

  void _selectLastWeek() {
    final now = DateTime.now();
    setState(() {
      _mode = _DateRangeMode.lastWeek;
      _endDate = now;
      _startDate = now.subtract(const Duration(days: 6));
    });
    _loadData();
  }

  void _selectLastMonth() {
    final now = DateTime.now();
    final lastMonthStart = DateTime(now.year, now.month - 1, 1);
    final lastMonthEnd = DateTime(now.year, now.month, 0);
    setState(() {
      _mode = _DateRangeMode.lastMonth;
      _startDate = lastMonthStart;
      _endDate = lastMonthEnd;
    });
    _loadData();
  }

  Future<void> _selectCustomRange() async {
    final now = DateTime.now();
    final picked = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2020),
      lastDate: now,
      initialDateRange: DateTimeRange(start: _startDate, end: _endDate),
      builder: (context, child) {
        return Localizations.override(
          context: context,
          locale: const Locale('zh', 'CN'),
          child: Theme(
            data: ThemeData.light().copyWith(
              colorScheme: const ColorScheme.light(primary: Colors.green),
            ),
            child: child!,
          ),
        );
      },
    );

    if (picked != null) {
      setState(() {
        _mode = _DateRangeMode.custom;
        _startDate = picked.start;
        _endDate = picked.end;
      });
      _loadData();
    }
  }

  Future<void> _editTransaction(Transaction transaction) async {
    final amountController =
        TextEditingController(text: formatAmount(transaction.amount));
    var selectedVeg = transaction.vegetable;
    var selectedDate = DateTime.parse(transaction.date);

    final options = <String>[
      for (final v in _allVegetables) v.name,
      if (!_allVegetables.any((v) => v.name == transaction.vegetable))
        transaction.vegetable,
    ];

    final updated = await showDialog<Transaction>(
      context: context,
      builder: (dialogContext) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            return AlertDialog(
              title: const Text(
                '修改记录',
                style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
              ),
              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Text('菜品', style: TextStyle(fontSize: 14)),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: options.map((name) {
                        final active = selectedVeg == name;
                        return ChoiceChip(
                          label: Text(name),
                          selected: active,
                          selectedColor: Colors.green.shade100,
                          onSelected: (_) {
                            setDialogState(() => selectedVeg = name);
                          },
                        );
                      }).toList(),
                    ),
                    const SizedBox(height: 14),
                    const Text('金额（元）', style: TextStyle(fontSize: 14)),
                    const SizedBox(height: 6),
                    TextField(
                      controller: amountController,
                      keyboardType:
                          const TextInputType.numberWithOptions(decimal: true),
                      style: const TextStyle(
                        fontSize: 22,
                        fontWeight: FontWeight.bold,
                      ),
                      decoration: const InputDecoration(
                        border: OutlineInputBorder(),
                        suffixText: '元',
                      ),
                    ),
                    const SizedBox(height: 14),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          '日期：${formatDateKey(selectedDate)}',
                          style: const TextStyle(fontSize: 15),
                        ),
                        TextButton.icon(
                          onPressed: () async {
                            final picked = await showDatePicker(
                              context: context,
                              initialDate: selectedDate,
                              firstDate: DateTime(2020),
                              lastDate: DateTime.now(),
                              locale: const Locale('zh', 'CN'),
                            );
                            if (picked != null) {
                              setDialogState(() => selectedDate = picked);
                            }
                          },
                          icon: const Icon(Icons.calendar_today, size: 18),
                          label: const Text('改日期'),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(dialogContext),
                  child: const Text('取消', style: TextStyle(fontSize: 16)),
                ),
                ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.green,
                    foregroundColor: Colors.white,
                  ),
                  onPressed: () {
                    final parsed = double.tryParse(amountController.text.trim());
                    if (parsed == null || parsed <= 0) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('请输入大于 0 的有效金额')),
                      );
                      return;
                    }
                    Navigator.pop(
                      dialogContext,
                      transaction.copyWith(
                        vegetable: selectedVeg,
                        amount: parsed,
                        date: formatDateKey(selectedDate),
                      ),
                    );
                  },
                  child: const Text('保存', style: TextStyle(fontSize: 16)),
                ),
              ],
            );
          },
        );
      },
    );

    amountController.dispose();

    if (updated != null) {
      await StorageService.updateTransaction(updated);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('✓ 已更新记录', style: TextStyle(fontSize: 16)),
            backgroundColor: Colors.green,
            duration: Duration(seconds: 1),
          ),
        );
      }
      await _loadData();
    }
  }

  Future<void> _deleteTransaction(Transaction transaction) async {
    SoundService.playDelete();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text(
          '确认删除',
          style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
        ),
        content: Text(
          '确定要删除这笔记录吗？\n\n${transaction.vegetable}：${formatAmount(transaction.amount)} 元',
          style: const TextStyle(fontSize: 16),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('取消', style: TextStyle(fontSize: 18)),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            style: TextButton.styleFrom(foregroundColor: Colors.red),
            child: const Text('删除', style: TextStyle(fontSize: 18)),
          ),
        ],
      ),
    );

    if (confirmed == true) {
      SoundService.playDelete();
      await StorageService.deleteTransaction(transaction.id);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('已删除', style: TextStyle(fontSize: 16)),
            backgroundColor: Colors.orange,
          ),
        );
      }
      await _loadData();
    }
  }

  String _formatDate(String dateStr) {
    final date = DateTime.parse(dateStr);
    final now = DateTime.now();
    if (date.year != now.year) {
      return '${date.year}年${date.month}月${date.day}日';
    }
    return '${date.month}月${date.day}日';
  }

  String _getLunarDate(String dateStr) {
    final date = DateTime.parse(dateStr);
    return LunarHelper.getLunarDate(date);
  }

  String _formatDateRange() {
    final now = DateTime.now();
    final showYear = _startDate.year != now.year || _endDate.year != now.year;
    final start = showYear
        ? '${_startDate.year}年${_startDate.month}月${_startDate.day}日'
        : '${_startDate.month}月${_startDate.day}日';
    final end = showYear
        ? '${_endDate.year}年${_endDate.month}月${_endDate.day}日'
        : '${_endDate.month}月${_endDate.day}日';
    return '$start - $end';
  }

  String get _headerTitle {
    switch (_mode) {
      case _DateRangeMode.thisMonth:
        return '本月销售总额';
      case _DateRangeMode.lastWeek:
        return '近7天销售总额';
      case _DateRangeMode.lastMonth:
        return '上月销售总额';
      case _DateRangeMode.custom:
        return '期间销售总额';
    }
  }

  Map<String, List<Transaction>> _groupByDate() {
    final grouped = <String, List<Transaction>>{};
    for (final t in _transactions) {
      grouped.putIfAbsent(t.date, () => <Transaction>[]).add(t);
    }
    return grouped;
  }

  @override
  Widget build(BuildContext context) {
    final vegInfo =
        _vegetableInfo ?? VegetableConfig.fallbackForName(widget.vegetable);

    return Scaffold(
      appBar: AppBar(
        title: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            VegetableAvatar(
              vegetable: vegInfo,
              size: 32,
              borderColor: Colors.white,
              borderWidth: 2,
            ),
            const SizedBox(width: 8),
            Text(
              widget.vegetable,
              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 22),
            ),
          ],
        ),
        centerTitle: true,
        backgroundColor: Colors.green,
        foregroundColor: Colors.white,
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : Column(
              children: [
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(20),
                  color: Colors.green,
                  child: Column(
                    children: [
                      Text(
                        _headerTitle,
                        style: const TextStyle(
                          fontSize: 18,
                          color: Colors.white70,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 32,
                          vertical: 14,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(30),
                        ),
                        child: Text(
                          '${formatAmount(_total)} 元',
                          style: const TextStyle(
                            fontSize: 38,
                            fontWeight: FontWeight.w900,
                            color: Colors.green,
                          ),
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        '共 ${_transactions.length} 笔记录',
                        style: const TextStyle(
                          fontSize: 14,
                          color: Colors.white70,
                        ),
                      ),
                    ],
                  ),
                ),

                // 时间范围选择
                Container(
                  padding: const EdgeInsets.all(12),
                  color: Colors.grey.shade100,
                  child: Column(
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: _buildQuickButton(
                              '本月',
                              _mode == _DateRangeMode.thisMonth,
                              _switchToThisMonth,
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: _buildQuickButton(
                              '近7天',
                              _mode == _DateRangeMode.lastWeek,
                              _selectLastWeek,
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: _buildQuickButton(
                              '上月',
                              _mode == _DateRangeMode.lastMonth,
                              _selectLastMonth,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      GestureDetector(
                        onTap: _selectCustomRange,
                        child: Container(
                          width: double.infinity,
                          padding: const EdgeInsets.symmetric(vertical: 12),
                          decoration: BoxDecoration(
                            color: _mode == _DateRangeMode.custom
                                ? Colors.green.shade50
                                : Colors.white,
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(color: Colors.green, width: 2),
                          ),
                          child: Center(
                            child: Text(
                              _mode == _DateRangeMode.thisMonth
                                  ? '📅 自定义日期范围'
                                  : '📅 ${_formatDateRange()}',
                              style: TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.bold,
                                color: Colors.green.shade700,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),

                // 交易记录列表（按日期分组，支持编辑和删除）
                Expanded(
                  child: _transactions.isEmpty
                      ? Center(
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(
                                Icons.inbox,
                                size: 64,
                                color: Colors.grey.shade400,
                              ),
                              const SizedBox(height: 16),
                              Text(
                                '该时段暂无记录',
                                style: TextStyle(
                                  fontSize: 18,
                                  color: Colors.grey.shade600,
                                ),
                              ),
                            ],
                          ),
                        )
                      : ListView(
                          padding: const EdgeInsets.all(16),
                          children: _buildTransactionList(),
                        ),
                ),
              ],
            ),
    );
  }

  List<Widget> _buildTransactionList() {
    final grouped = _groupByDate();
    final widgets = <Widget>[];

    for (final entry in grouped.entries) {
      final date = entry.key;
      final transactions = entry.value;
      var dayCents = 0;
      for (final t in transactions) {
        dayCents += amountToCents(t.amount);
      }
      final dayTotal = centsToAmount(dayCents);

      widgets.add(
        Padding(
          padding: const EdgeInsets.only(top: 8, bottom: 8),
          child: Row(
            children: [
              Text(
                _formatDate(date),
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                  color: Colors.green,
                ),
              ),
              const SizedBox(width: 8),
              Text(
                _getLunarDate(date),
                style: TextStyle(fontSize: 13, color: Colors.grey.shade500),
              ),
              const Spacer(),
              Text(
                '小计 ${formatAmount(dayTotal)} 元',
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.bold,
                  color: Colors.green,
                ),
              ),
            ],
          ),
        ),
      );

      for (final t in transactions) {
        widgets.add(
          Container(
            margin: const EdgeInsets.only(bottom: 8),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(12),
              boxShadow: [
                BoxShadow(
                  color: Colors.green.withOpacity(0.08),
                  blurRadius: 6,
                  offset: const Offset(0, 2),
                ),
              ],
            ),
            child: Row(
              children: [
                SizedBox(
                  width: 52,
                  child: Text(
                    _getTimeFromTimestamp(t.timestamp),
                    style: TextStyle(fontSize: 13, color: Colors.grey.shade500),
                  ),
                ),
                Expanded(
                  child: Text(
                    '${formatAmount(t.amount)} 元',
                    style: const TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.bold,
                      color: Colors.black87,
                    ),
                  ),
                ),
                IconButton(
                  tooltip: '修改',
                  onPressed: () => _editTransaction(t),
                  icon: Icon(Icons.edit_outlined, color: Colors.blue.shade600),
                  style: IconButton.styleFrom(
                    backgroundColor: Colors.blue.shade50,
                  ),
                ),
                const SizedBox(width: 6),
                IconButton(
                  tooltip: '删除',
                  onPressed: () => _deleteTransaction(t),
                  icon: Icon(Icons.delete_outline, color: Colors.red.shade400),
                  style: IconButton.styleFrom(
                    backgroundColor: Colors.red.shade50,
                  ),
                ),
              ],
            ),
          ),
        );
      }
    }

    return widgets;
  }

  String _getTimeFromTimestamp(int timestamp) {
    final date = DateTime.fromMillisecondsSinceEpoch(timestamp);
    return '${date.hour.toString().padLeft(2, '0')}:${date.minute.toString().padLeft(2, '0')}';
  }

  Widget _buildQuickButton(String label, bool isActive, VoidCallback onTap) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 10),
        decoration: BoxDecoration(
          color: isActive ? Colors.green : Colors.white,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: Colors.green),
        ),
        child: Center(
          child: Text(
            label,
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.bold,
              color: isActive ? Colors.white : Colors.green,
            ),
          ),
        ),
      ),
    );
  }
}
