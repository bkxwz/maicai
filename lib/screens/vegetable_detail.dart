import 'package:flutter/material.dart';
import '../models/record.dart';
import '../models/vegetable.dart';
import '../services/sound_service.dart';
import '../services/storage_service.dart';
import '../services/vegetable_service.dart';
import '../utils/format.dart';
import '../utils/period_filter.dart';
import '../widgets/vegetable_avatar.dart';

class VegetableDetailScreen extends StatefulWidget {
  final String vegetable;
  final IncomeGranularity initialGranularity;
  final int initialPeriodOffset;
  final DateTime? initialCustomStart;
  final DateTime? initialCustomEnd;

  const VegetableDetailScreen({
    super.key,
    required this.vegetable,
    this.initialGranularity = IncomeGranularity.month,
    this.initialPeriodOffset = 0,
    this.initialCustomStart,
    this.initialCustomEnd,
  });

  @override
  State<VegetableDetailScreen> createState() => _VegetableDetailScreenState();
}

class _VegetableDetailScreenState extends State<VegetableDetailScreen> {
  late IncomeGranularity _granularity;
  late int _periodOffset;
  DateTime? _customStart;
  DateTime? _customEnd;

  List<Transaction> _allVegTransactions = [];
  List<Transaction> _transactions = [];
  List<VegetableInfo> _allVegetables = [];
  VegetableInfo? _vegetableInfo;
  double _total = 0;
  int _dayCount = 0;
  String _periodTitle = '';
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _granularity = widget.initialGranularity;
    _periodOffset = widget.initialPeriodOffset;
    _customStart = widget.initialCustomStart;
    _customEnd = widget.initialCustomEnd;
    _loadData();
  }

  Future<void> _loadData() async {
    final vegInfo = await VegetableService.findInfo(widget.vegetable);
    final allVegs = await VegetableService.getVegetables();
    final allTransactions = await StorageService.getAllTransactions();
    final vegTransactions =
        allTransactions.where((t) => t.vegetable == widget.vegetable).toList();

    if (!mounted) return;
    _vegetableInfo = vegInfo;
    _allVegetables = allVegs;
    _allVegTransactions = vegTransactions;
    _recomputeForPeriod();
  }

  void _recomputeForPeriod() {
    final now = DateTime.now();
    List<Transaction> filtered;
    String title;

    if (_granularity == IncomeGranularity.all) {
      filtered = List<Transaction>.from(_allVegTransactions);
      if (filtered.isNotEmpty) {
        final dates = filtered.map((t) => t.date).toList()..sort();
        title = formatPeriodTitle(
          IncomeGranularity.all,
          now,
          now,
          now: now,
          earliestAll: DateTime.parse(dates.first),
          latestAll: DateTime.parse(dates.last),
        );
      } else {
        title = '全部历史';
      }
    } else {
      final (start, end) = computePeriodBounds(
        _granularity,
        _periodOffset,
        customStart: _customStart,
        customEnd: _customEnd,
        now: now,
      );
      final startKey = formatDateKey(start);
      final endKey = formatDateKey(end);
      filtered = _allVegTransactions
          .where(
            (t) =>
                t.date.compareTo(startKey) >= 0 &&
                t.date.compareTo(endKey) <= 0,
          )
          .toList();
      title = formatPeriodTitle(_granularity, start, end, now: now);
    }

    var totalCents = 0;
    final daySet = <String>{};
    for (final t in filtered) {
      totalCents += amountToCents(t.amount);
      daySet.add(t.date);
    }

    setState(() {
      _transactions = filtered;
      _total = centsToAmount(totalCents);
      _dayCount = daySet.length;
      _periodTitle = title;
      _isLoading = false;
    });
  }

  void _selectGranularity(IncomeGranularity g) {
    SoundService.playKeyClick();
    _granularity = g;
    _periodOffset = 0;
    _recomputeForPeriod();
  }

  void _shiftPeriod(int delta) {
    if (delta > 0 && _periodOffset >= 0) return;
    SoundService.playKeyClick();
    _periodOffset += delta;
    _recomputeForPeriod();
  }

  void _jumpToCurrent() {
    SoundService.playKeyClick();
    if (_granularity == IncomeGranularity.custom) {
      _granularity = IncomeGranularity.month;
    }
    _periodOffset = 0;
    _recomputeForPeriod();
  }

  Future<void> _selectCustomRange() async {
    SoundService.playKeyClick();
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final (curStart, curEnd) = _granularity == IncomeGranularity.all
        ? (DateTime(now.year, now.month, 1), today)
        : computePeriodBounds(
            _granularity,
            _periodOffset,
            customStart: _customStart,
            customEnd: _customEnd,
            now: now,
          );

    final picked = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2020),
      lastDate: today,
      initialDateRange: DateTimeRange(
        start: curStart.isAfter(today) ? today : curStart,
        end: curEnd.isAfter(today) ? today : curEnd,
      ),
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
      _granularity = IncomeGranularity.custom;
      _customStart = picked.start;
      _customEnd = picked.end;
      _recomputeForPeriod();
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
                      SoundService.playError();
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('请输入大于 0 的有效金额')),
                      );
                      return;
                    }
                    if (isSingleAmountExceeded(parsed)) {
                      SoundService.playError();
                      amountController.clear();
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text('数据错误，请重新输入'),
                          backgroundColor: Colors.orange,
                        ),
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
    const weekdays = ['周日', '周一', '周二', '周三', '周四', '周五', '周六'];
    final weekday = weekdays[date.weekday % 7];
    final now = DateTime.now();
    if (date.year != now.year) {
      return '${date.year}年${date.month}月${date.day}日 $weekday';
    }
    return '${date.month}月${date.day}日 $weekday';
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
                // 与总收入页完全对齐的筛选区（按周/按月/按年/全部 + 日期选择）及总额卡片
                _buildSummaryHeader(),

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
                          padding: EdgeInsets.fromLTRB(
                            16,
                            16,
                            16,
                            16 + MediaQuery.paddingOf(context).bottom,
                          ),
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

  Widget _buildSummaryHeader() {
    final canStep = _granularity == IncomeGranularity.week ||
        _granularity == IncomeGranularity.month ||
        _granularity == IncomeGranularity.year;
    final prevLabel = _granularity == IncomeGranularity.week
        ? '上周'
        : (_granularity == IncomeGranularity.month ? '上月' : '去年');
    final nextLabel = _granularity == IncomeGranularity.week
        ? '下周'
        : (_granularity == IncomeGranularity.month ? '下月' : '明年');
    final canGoNext = _periodOffset < 0;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(16, 6, 16, 16),
      decoration: const BoxDecoration(
        color: Colors.green,
        borderRadius: BorderRadius.vertical(bottom: Radius.circular(22)),
      ),
      child: Column(
        children: [
          // 4 个大按钮切换粒度（与总收入页对齐）
          Row(
            children: [
              _buildGranularityTab('按周', IncomeGranularity.week),
              const SizedBox(width: 8),
              _buildGranularityTab('按月', IncomeGranularity.month),
              const SizedBox(width: 8),
              _buildGranularityTab('按年', IncomeGranularity.year),
              const SizedBox(width: 8),
              _buildGranularityTab('全部', IncomeGranularity.all),
            ],
          ),
          const SizedBox(height: 10),

          // 上一期 / 日期胶囊（点击自定义日期） / 下一期
          Row(
            children: [
              if (canStep)
                _buildStepButton(
                  icon: Icons.chevron_left,
                  label: prevLabel,
                  enabled: true,
                  iconFirst: true,
                  onTap: () => _shiftPeriod(-1),
                ),
              if (canStep) const SizedBox(width: 8),
              Expanded(
                child: GestureDetector(
                  onTap: _selectCustomRange,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 9,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.white.withOpacity(0.18),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: Colors.white.withOpacity(0.35),
                        width: 1,
                      ),
                    ),
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Text(
                            _periodTitle,
                            style: const TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.bold,
                              color: Colors.white,
                            ),
                          ),
                          const SizedBox(width: 6),
                          const Icon(
                            Icons.date_range_rounded,
                            size: 16,
                            color: Colors.white70,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
              if (canStep) const SizedBox(width: 8),
              if (canStep)
                _buildStepButton(
                  icon: Icons.chevron_right,
                  label: nextLabel,
                  enabled: canGoNext,
                  iconFirst: false,
                  onTap: canGoNext ? () => _shiftPeriod(1) : null,
                ),
            ],
          ),

          if (_periodOffset < 0 || _granularity == IncomeGranularity.custom)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: GestureDetector(
                onTap: _jumpToCurrent,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.white.withOpacity(0.22),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    _granularity == IncomeGranularity.week
                        ? '↩ 回到本周'
                        : (_granularity == IncomeGranularity.year
                            ? '↩ 回到今年'
                            : '↩ 回到本月'),
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.bold,
                      color: Colors.yellow.shade200,
                    ),
                  ),
                ),
              ),
            ),

          const SizedBox(height: 12),

          // 单菜销售总额大卡
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(18),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withOpacity(0.10),
                  blurRadius: 10,
                  offset: const Offset(0, 4),
                ),
              ],
            ),
            child: Column(
              children: [
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    '¥ ${formatAmount(_total)} 元',
                    style: TextStyle(
                      fontSize: 36,
                      fontWeight: FontWeight.w900,
                      color: Colors.green.shade700,
                    ),
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  '共 $_dayCount 天 · ${_transactions.length} 笔记录',
                  style: TextStyle(
                    fontSize: 14,
                    color: Colors.grey.shade700,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildGranularityTab(String label, IncomeGranularity g) {
    final active = _granularity == g;
    return Expanded(
      child: GestureDetector(
        onTap: () => _selectGranularity(g),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 9),
          decoration: BoxDecoration(
            color: active ? Colors.white : Colors.white.withOpacity(0.18),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Center(
            child: Text(
              label,
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.bold,
                color: active ? Colors.green.shade700 : Colors.white,
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildStepButton({
    required IconData icon,
    required String label,
    required bool enabled,
    required bool iconFirst,
    VoidCallback? onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
        decoration: BoxDecoration(
          color: enabled
              ? Colors.white.withOpacity(0.24)
              : Colors.white.withOpacity(0.08),
          borderRadius: BorderRadius.circular(14),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (iconFirst)
              Icon(
                icon,
                size: 20,
                color: enabled ? Colors.white : Colors.white38,
              ),
            Text(
              label,
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.bold,
                color: enabled ? Colors.white : Colors.white38,
              ),
            ),
            if (!iconFirst)
              Icon(
                icon,
                size: 20,
                color: enabled ? Colors.white : Colors.white38,
              ),
          ],
        ),
      ),
    );
  }
}
