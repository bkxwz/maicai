import 'package:flutter/material.dart';
import '../models/record.dart';
import '../models/vegetable.dart';
import '../services/export_service.dart';
import '../services/sound_service.dart';
import '../services/storage_service.dart';
import '../services/vegetable_service.dart';
import '../utils/format.dart';
import '../widgets/vegetable_avatar.dart';
import 'vegetable_detail.dart';

enum _IncomePeriod { thisMonth, thisWeek, thisYear, all }

class _VegetableStat {
  final VegetableInfo info;
  final double amount;
  final int count;

  const _VegetableStat({
    required this.info,
    required this.amount,
    required this.count,
  });
}

class HistoryScreen extends StatefulWidget {
  const HistoryScreen({super.key});

  @override
  State<HistoryScreen> createState() => _HistoryScreenState();
}

class _HistoryScreenState extends State<HistoryScreen> {
  _IncomePeriod _period = _IncomePeriod.thisMonth;
  List<Transaction> _allTransactions = [];
  Map<String, VegetableInfo> _vegetableMap = {};
  bool _isLoading = true;

  List<DailyRecord> _filteredRecords = [];
  List<_VegetableStat> _vegetableStats = [];
  double _periodTotal = 0;
  int _periodTxCount = 0;
  String _dateRangeLabel = '';

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    final configured = await VegetableService.getVegetables();
    final transactions = await StorageService.getAllTransactions();

    final map = <String, VegetableInfo>{
      for (final v in configured) v.name: v,
    };
    for (final t in transactions) {
      map.putIfAbsent(t.vegetable, () => VegetableConfig.fallbackForName(t.vegetable));
    }

    if (!mounted) return;
    _allTransactions = transactions;
    _vegetableMap = map;
    _recomputeForPeriod();
  }

  String _formatShortDate(DateTime date, {required bool showYear}) {
    if (showYear) {
      return '${date.year}年${date.month}月${date.day}日';
    }
    return '${date.month}月${date.day}日';
  }

  void _recomputeForPeriod() {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    String? startKey;
    DateTime? rangeStart;

    switch (_period) {
      case _IncomePeriod.thisMonth:
        rangeStart = DateTime(now.year, now.month, 1);
        startKey = formatDateKey(rangeStart);
        break;
      case _IncomePeriod.thisWeek:
        // 本周一至今天
        final monday = today.subtract(Duration(days: today.weekday - 1));
        rangeStart = monday;
        startKey = formatDateKey(rangeStart);
        break;
      case _IncomePeriod.thisYear:
        rangeStart = DateTime(now.year, 1, 1);
        startKey = formatDateKey(rangeStart);
        break;
      case _IncomePeriod.all:
        rangeStart = null;
        startKey = null;
        break;
    }

    final filteredTx = startKey == null
        ? _allTransactions
        : _allTransactions
            .where((t) => t.date.compareTo(startKey!) >= 0)
            .toList();

    var totalCents = 0;
    final vegCents = <String, int>{};
    final vegCounts = <String, int>{};
    final dailyCentsMap = <String, Map<String, int>>{};

    for (final t in filteredTx) {
      final cents = amountToCents(t.amount);
      totalCents += cents;
      vegCents[t.vegetable] = (vegCents[t.vegetable] ?? 0) + cents;
      vegCounts[t.vegetable] = (vegCounts[t.vegetable] ?? 0) + 1;

      final dayMap = dailyCentsMap.putIfAbsent(t.date, () => <String, int>{});
      dayMap[t.vegetable] = (dayMap[t.vegetable] ?? 0) + cents;
    }

    final stats = vegCents.entries
        .where((e) => e.value > 0)
        .map(
          (e) => _VegetableStat(
            info: _vegetableMap[e.key] ?? VegetableConfig.fallbackForName(e.key),
            amount: centsToAmount(e.value),
            count: vegCounts[e.key] ?? 0,
          ),
        )
        .toList()
      ..sort((a, b) => b.amount.compareTo(a.amount));

    final records = dailyCentsMap.entries.map((entry) {
      return DailyRecord(
        date: entry.key,
        amounts: {
          for (final kv in entry.value.entries) kv.key: centsToAmount(kv.value),
        },
      );
    }).toList()
      ..sort((a, b) => b.date.compareTo(a.date));

    String rangeLabel;
    if (rangeStart != null) {
      final showYear =
          _period == _IncomePeriod.thisYear || rangeStart.year != today.year;
      rangeLabel =
          '${_formatShortDate(rangeStart, showYear: showYear)} 至 ${_formatShortDate(today, showYear: showYear)}';
    } else if (records.isNotEmpty) {
      final earliest = DateTime.parse(records.last.date);
      final latest = DateTime.parse(records.first.date);
      rangeLabel =
          '${_formatShortDate(earliest, showYear: true)} 至 ${_formatShortDate(latest, showYear: true)}';
    } else {
      rangeLabel = '全部历史记录';
    }

    setState(() {
      _periodTotal = centsToAmount(totalCents);
      _periodTxCount = filteredTx.length;
      _vegetableStats = stats;
      _filteredRecords = records;
      _dateRangeLabel = rangeLabel;
      _isLoading = false;
    });
  }

  void _selectPeriod(_IncomePeriod period) {
    if (_period == period) return;
    SoundService.playKeyClick();
    _period = period;
    _recomputeForPeriod();
  }

  String _formatDateWithWeekday(String dateStr) {
    final date = DateTime.parse(dateStr);
    const weekdays = ['周日', '周一', '周二', '周三', '周四', '周五', '周六'];
    final weekday = weekdays[date.weekday % 7];
    final now = DateTime.now();
    if (date.year != now.year) {
      return '${date.year}年${date.month}月${date.day}日 $weekday';
    }
    return '${date.month}月${date.day}日 $weekday';
  }

  bool _isToday(String dateStr) => dateStr == formatDateKey(DateTime.now());

  Future<void> _exportSummary() async {
    try {
      await ExportService.shareSummary();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('分享失败：$e')),
        );
      }
    }
  }

  Future<void> _openVegetableDetail(String vegetable) async {
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => VegetableDetailScreen(vegetable: vegetable),
      ),
    );
    await _loadData();
  }

  Future<void> _showDayTransactions(DailyRecord record) async {
    final transactions = await StorageService.getTransactionsByDate(record.date);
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
                            '${_formatDateWithWeekday(record.date)} 明细',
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
                          child: Text('当日暂无明细', style: TextStyle(fontSize: 16)),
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
                              final vegInfo = _vegetableMap[t.vegetable] ??
                                  VegetableConfig.fallbackForName(t.vegetable);
                              final time = DateTime.fromMillisecondsSinceEpoch(
                                t.timestamp,
                              );
                              final timeStr =
                                  '${time.hour.toString().padLeft(2, '0')}:${time.minute.toString().padLeft(2, '0')}';
                              return ListTile(
                                leading: VegetableAvatar(
                                  vegetable: vegInfo,
                                  size: 42,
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
                                    await _loadData();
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
    return Scaffold(
      backgroundColor: Colors.grey.shade100,
      appBar: AppBar(
        title: const Text(
          '总收入',
          style: TextStyle(fontWeight: FontWeight.bold, fontSize: 22),
        ),
        centerTitle: true,
        backgroundColor: Colors.green,
        foregroundColor: Colors.white,
        actions: [
          IconButton(
            onPressed: _exportSummary,
            icon: const Icon(Icons.share, size: 26),
            tooltip: '分享统计',
          ),
        ],
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: EdgeInsets.zero,
              children: [
                _buildSummaryHeader(),
                if (_filteredRecords.isEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 64),
                    child: Column(
                      children: [
                        Icon(
                          Icons.inbox,
                          size: 64,
                          color: Colors.grey.shade400,
                        ),
                        const SizedBox(height: 12),
                        Text(
                          '该时段暂无收入记录',
                          style: TextStyle(
                            fontSize: 18,
                            color: Colors.grey.shade600,
                          ),
                        ),
                      ],
                    ),
                  )
                else ...[
                  _buildSectionTitle('各菜品收入', '点菜品看明细'),
                  ..._vegetableStats.map(_buildVegetableRankCard),
                  const SizedBox(height: 8),
                  _buildSectionTitle('每日明细', '点日期查/删单笔'),
                  ..._filteredRecords.map(_buildDayCard),
                  const SizedBox(height: 24),
                ],
              ],
            ),
    );
  }

  Widget _buildSummaryHeader() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 20),
      decoration: const BoxDecoration(
        color: Colors.green,
        borderRadius: BorderRadius.vertical(bottom: Radius.circular(22)),
      ),
      child: Column(
        children: [
          Row(
            children: [
              _buildPeriodTab('本月', _IncomePeriod.thisMonth),
              const SizedBox(width: 8),
              _buildPeriodTab('本周', _IncomePeriod.thisWeek),
              const SizedBox(width: 8),
              _buildPeriodTab('本年', _IncomePeriod.thisYear),
              const SizedBox(width: 8),
              _buildPeriodTab('全部', _IncomePeriod.all),
            ],
          ),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
            decoration: BoxDecoration(
              color: Colors.white.withOpacity(0.18),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(
                  Icons.date_range_rounded,
                  size: 16,
                  color: Colors.white,
                ),
                const SizedBox(width: 6),
                Text(
                  _dateRangeLabel,
                  style: const TextStyle(
                    fontSize: 14,
                    color: Colors.white,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 14),
            decoration: BoxDecoration(
              color: Colors.amber.shade300,
              borderRadius: BorderRadius.circular(22),
              border: Border.all(color: Colors.white, width: 2.5),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withOpacity(0.18),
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
                    '${formatAmount(_periodTotal)} 元',
                    style: TextStyle(
                      fontSize: 42,
                      fontWeight: FontWeight.w900,
                      color: Colors.brown.shade900,
                    ),
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  '共 ${_filteredRecords.length} 天 · $_periodTxCount 笔收入',
                  style: TextStyle(
                    fontSize: 14,
                    color: Colors.brown.shade800,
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

  Widget _buildPeriodTab(String label, _IncomePeriod period) {
    final active = _period == period;
    return Expanded(
      child: GestureDetector(
        onTap: () => _selectPeriod(period),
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

  Widget _buildSectionTitle(String title, String hint) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            title,
            style: const TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.bold,
              color: Colors.black87,
            ),
          ),
          Text(
            hint,
            style: TextStyle(fontSize: 13, color: Colors.grey.shade600),
          ),
        ],
      ),
    );
  }

  Widget _buildVegetableRankCard(_VegetableStat stat) {
    final maxAmount =
        _vegetableStats.isNotEmpty ? _vegetableStats.first.amount : 1.0;
    final ratio =
        maxAmount > 0 ? (stat.amount / maxAmount).clamp(0.06, 1.0) : 0.0;

    return Container(
      margin: const EdgeInsets.fromLTRB(16, 0, 16, 10),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.05),
            blurRadius: 6,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(14),
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: () => _openVegetableDetail(stat.info.name),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            child: Row(
              children: [
                VegetableAvatar(
                  vegetable: stat.info,
                  size: 46,
                  borderColor: Colors.green.shade300,
                  borderWidth: 2,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Text(
                            stat.info.name,
                            style: const TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.bold,
                              color: Colors.black87,
                            ),
                          ),
                          const SizedBox(width: 8),
                          Text(
                            '${stat.count} 笔',
                            style: TextStyle(
                              fontSize: 13,
                              color: Colors.grey.shade600,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(4),
                        child: LinearProgressIndicator(
                          value: ratio,
                          minHeight: 7,
                          backgroundColor: Colors.grey.shade200,
                          color: Colors.green,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                Text(
                  '${formatAmount(stat.amount)} 元',
                  style: TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w900,
                    color: Colors.green.shade700,
                  ),
                ),
                const SizedBox(width: 2),
                Icon(Icons.chevron_right, color: Colors.grey.shade400),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildDayCard(DailyRecord record) {
    final isToday = _isToday(record.date);

    // 仅展示当天实际卖出的菜品（按金额降序），告别满屏 0 元
    final soldEntries = record.amounts.entries
        .where((e) => e.value > 0)
        .toList()
      ..sort((a, b) => b.value.compareTo(a.value));

    return Container(
      margin: const EdgeInsets.fromLTRB(16, 0, 16, 10),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: isToday ? Border.all(color: Colors.green, width: 2) : null,
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.05),
            blurRadius: 6,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(14),
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: () => _showDayTransactions(record),
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    if (isToday)
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 2,
                        ),
                        margin: const EdgeInsets.only(right: 6),
                        decoration: BoxDecoration(
                          color: Colors.green,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: const Text(
                          '今天',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.bold,
                            color: Colors.white,
                          ),
                        ),
                      ),
                    Expanded(
                      child: Text(
                        _formatDateWithWeekday(record.date),
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                          color: Colors.black87,
                        ),
                      ),
                    ),
                    Text(
                      '${formatAmount(record.total)} 元',
                      style: TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.w900,
                        color: Colors.green.shade700,
                      ),
                    ),
                  ],
                ),
                if (soldEntries.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: soldEntries.map((entry) {
                      final vegInfo = _vegetableMap[entry.key] ??
                          VegetableConfig.fallbackForName(entry.key);
                      return Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 5,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.green.shade50,
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(color: Colors.green.shade200),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            VegetableAvatar(
                              vegetable: vegInfo,
                              size: 22,
                              borderWidth: 1,
                            ),
                            const SizedBox(width: 6),
                            Text(
                              '${entry.key} ${formatAmount(entry.value)}元',
                              style: TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.bold,
                                color: Colors.green.shade800,
                              ),
                            ),
                          ],
                        ),
                      );
                    }).toList(),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
