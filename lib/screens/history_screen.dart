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

enum _IncomeGranularity { week, month, year, all, custom }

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
  _IncomeGranularity _granularity = _IncomeGranularity.month;
  int _periodOffset = 0; // 0=当前期, -1=上一期, -2=上两期...
  DateTime? _customStart;
  DateTime? _customEnd;

  List<Transaction> _allTransactions = [];
  Map<String, VegetableInfo> _vegetableMap = {};
  bool _isLoading = true;

  List<DailyRecord> _filteredRecords = [];
  List<_VegetableStat> _vegetableStats = [];
  double _periodTotal = 0;
  int _periodTxCount = 0;
  String _periodTitle = '';
  String? _comparisonText;
  bool _comparisonIsUp = true;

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
      map.putIfAbsent(
        t.vegetable,
        () => VegetableConfig.fallbackForName(t.vegetable),
      );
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

  /// 计算指定粒度 + 偏移量的起止日期
  (DateTime start, DateTime end) _computeBounds(
    _IncomeGranularity g,
    int offset,
  ) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);

    switch (g) {
      case _IncomeGranularity.week:
        final thisMonday = today.subtract(Duration(days: today.weekday - 1));
        final start = thisMonday.add(Duration(days: offset * 7));
        final end = offset == 0 ? today : start.add(const Duration(days: 6));
        return (start, end);
      case _IncomeGranularity.month:
        final start = DateTime(now.year, now.month + offset, 1);
        final end = offset == 0
            ? today
            : DateTime(start.year, start.month + 1, 0);
        return (start, end);
      case _IncomeGranularity.year:
        final year = now.year + offset;
        final start = DateTime(year, 1, 1);
        final end = offset == 0 ? today : DateTime(year, 12, 31);
        return (start, end);
      case _IncomeGranularity.custom:
        return (_customStart ?? today, _customEnd ?? today);
      case _IncomeGranularity.all:
        return (DateTime(2000, 1, 1), today);
    }
  }

  int _sumCentsInRange(DateTime start, DateTime end) {
    final startKey = formatDateKey(start);
    final endKey = formatDateKey(end);
    var cents = 0;
    for (final t in _allTransactions) {
      if (t.date.compareTo(startKey) >= 0 && t.date.compareTo(endKey) <= 0) {
        cents += amountToCents(t.amount);
      }
    }
    return cents;
  }

  void _recomputeForPeriod() {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);

    List<Transaction> filteredTx;
    String title;
    String? comparisonText;
    var comparisonIsUp = true;

    if (_granularity == _IncomeGranularity.all) {
      filteredTx = _allTransactions;
      title = '全部历史';
    } else {
      final (start, end) = _computeBounds(_granularity, _periodOffset);
      final startKey = formatDateKey(start);
      final endKey = formatDateKey(end);

      filteredTx = _allTransactions
          .where(
            (t) =>
                t.date.compareTo(startKey) >= 0 &&
                t.date.compareTo(endKey) <= 0,
          )
          .toList();

      final showYear = _granularity == _IncomeGranularity.year ||
          start.year != today.year ||
          end.year != today.year;

      switch (_granularity) {
        case _IncomeGranularity.week:
          title =
              '${_formatShortDate(start, showYear: showYear)} - ${_formatShortDate(end, showYear: showYear)}';
          break;
        case _IncomeGranularity.month:
          title = '${start.year}年${start.month}月';
          break;
        case _IncomeGranularity.year:
          title = '${start.year}年';
          break;
        case _IncomeGranularity.custom:
          title =
              '${_formatShortDate(start, showYear: showYear)} - ${_formatShortDate(end, showYear: showYear)}';
          break;
        case _IncomeGranularity.all:
          title = '全部历史';
          break;
      }

      // 计算大白话环比（与紧邻上一期对比）
      if (_granularity == _IncomeGranularity.week ||
          _granularity == _IncomeGranularity.month ||
          _granularity == _IncomeGranularity.year) {
        final (prevStart, prevEnd) =
            _computeBounds(_granularity, _periodOffset - 1);
        final prevCents = _sumCentsInRange(prevStart, prevEnd);
        if (prevCents > 0) {
          var currCents = 0;
          for (final t in filteredTx) {
            currCents += amountToCents(t.amount);
          }
          final diffCents = currCents - prevCents;
          final prevUnit = _granularity == _IncomeGranularity.week
              ? '前一周'
              : (_granularity == _IncomeGranularity.month ? '上个月' : '前一年');
          if (diffCents > 0) {
            comparisonIsUp = true;
            comparisonText =
                '比$prevUnit多卖 ${formatAmount(centsToAmount(diffCents))} 元 ↑';
          } else if (diffCents < 0) {
            comparisonIsUp = false;
            comparisonText =
                '比$prevUnit少卖 ${formatAmount(centsToAmount(-diffCents))} 元 ↓';
          } else {
            comparisonIsUp = true;
            comparisonText = '与$prevUnit持平';
          }
        }
      }
    }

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

    if (_granularity == _IncomeGranularity.all) {
      if (records.isNotEmpty) {
        final earliest = DateTime.parse(records.last.date);
        final latest = DateTime.parse(records.first.date);
        title =
            '${_formatShortDate(earliest, showYear: true)} - ${_formatShortDate(latest, showYear: true)}';
      } else {
        title = '全部历史';
      }
    }

    setState(() {
      _periodTotal = centsToAmount(totalCents);
      _periodTxCount = filteredTx.length;
      _vegetableStats = stats;
      _filteredRecords = records;
      _periodTitle = title;
      _comparisonText = comparisonText;
      _comparisonIsUp = comparisonIsUp;
      _isLoading = false;
    });
  }

  void _selectGranularity(_IncomeGranularity g) {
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
    if (_granularity == _IncomeGranularity.custom) {
      _granularity = _IncomeGranularity.month;
    }
    _periodOffset = 0;
    _recomputeForPeriod();
  }

  Future<void> _pickCustomRange() async {
    SoundService.playKeyClick();
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final (curStart, curEnd) = _granularity == _IncomeGranularity.all
        ? (DateTime(now.year, now.month, 1), today)
        : _computeBounds(_granularity, _periodOffset);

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
      _granularity = _IncomeGranularity.custom;
      _customStart = picked.start;
      _customEnd = picked.end;
      _recomputeForPeriod();
    }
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
              padding: EdgeInsets.only(
                bottom: MediaQuery.paddingOf(context).bottom,
              ),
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
    final canStep = _granularity == _IncomeGranularity.week ||
        _granularity == _IncomeGranularity.month ||
        _granularity == _IncomeGranularity.year;
    final prevLabel = _granularity == _IncomeGranularity.week
        ? '上周'
        : (_granularity == _IncomeGranularity.month ? '上月' : '去年');
    final nextLabel = _granularity == _IncomeGranularity.week
        ? '下周'
        : (_granularity == _IncomeGranularity.month ? '下月' : '明年');
    final canGoNext = _periodOffset < 0;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 18),
      decoration: const BoxDecoration(
        color: Colors.green,
        borderRadius: BorderRadius.vertical(bottom: Radius.circular(22)),
      ),
      child: Column(
        children: [
          // 第 1 层：时间维度切换（按周 / 按月 / 按年 / 全部）
          Row(
            children: [
              _buildGranularityTab('按周', _IncomeGranularity.week),
              const SizedBox(width: 8),
              _buildGranularityTab('按月', _IncomeGranularity.month),
              const SizedBox(width: 8),
              _buildGranularityTab('按年', _IncomeGranularity.year),
              const SizedBox(width: 8),
              _buildGranularityTab('全部', _IncomeGranularity.all),
            ],
          ),
          const SizedBox(height: 12),

          // 第 2 层：大按钮上一期 / 当前明确日期（点此可自定义）/ 下一期
          Row(
            children: [
              if (canStep)
                _buildStepButton(
                  icon: Icons.chevron_left_rounded,
                  label: prevLabel,
                  enabled: true,
                  iconFirst: true,
                  onTap: () => _shiftPeriod(-1),
                ),
              Expanded(
                child: GestureDetector(
                  onTap: _pickCustomRange,
                  child: Container(
                    margin: EdgeInsets.symmetric(horizontal: canStep ? 8 : 0),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 10,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.white.withOpacity(0.18),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: Colors.white.withOpacity(0.35),
                      ),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Flexible(
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(
                              _periodTitle,
                              style: const TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.bold,
                                color: Colors.white,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 5),
                        const Icon(
                          Icons.calendar_month_rounded,
                          size: 16,
                          color: Colors.white70,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              if (canStep)
                _buildStepButton(
                  icon: Icons.chevron_right_rounded,
                  label: nextLabel,
                  enabled: canGoNext,
                  iconFirst: false,
                  onTap: canGoNext ? () => _shiftPeriod(1) : null,
                ),
            ],
          ),

          if (_periodOffset < 0 || _granularity == _IncomeGranularity.custom)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: GestureDetector(
                onTap: _jumpToCurrent,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.white.withOpacity(0.22),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    _granularity == _IncomeGranularity.week
                        ? '↩ 回到本周'
                        : (_granularity == _IncomeGranularity.year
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

          // 红金暴富风格总额大卡
          Container(
            width: double.infinity,
            clipBehavior: Clip.antiAlias,
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  Color(0xFFE53935),
                  Color(0xFFC62828),
                  Color(0xFF9A1010),
                ],
              ),
              borderRadius: BorderRadius.circular(22),
              border: Border.all(color: const Color(0xFFFFD54F), width: 2.5),
              boxShadow: [
                BoxShadow(
                  color: const Color(0xFFFFB300).withOpacity(0.35),
                  blurRadius: 14,
                  offset: const Offset(0, 5),
                ),
              ],
            ),
            child: Stack(
              children: [
                // 右上角招财金元宝/¥淡金水印装饰
                Positioned(
                  right: -12,
                  top: -18,
                  child: Text(
                    '¥',
                    style: TextStyle(
                      fontSize: 112,
                      fontWeight: FontWeight.w900,
                      color: const Color(0xFFFFD54F).withOpacity(0.14),
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 20,
                    vertical: 14,
                  ),
                  child: Column(
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: const Color(0xFFFFD54F).withOpacity(0.22),
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(
                                color:
                                    const Color(0xFFFFE082).withOpacity(0.6),
                              ),
                            ),
                            child: const Text(
                              '💰 财源广进 · 总进账',
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.bold,
                                color: Color(0xFFFFECB3),
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          crossAxisAlignment: CrossAxisAlignment.baseline,
                          textBaseline: TextBaseline.alphabetic,
                          children: [
                            const Text(
                              '¥ ',
                              style: TextStyle(
                                fontSize: 28,
                                fontWeight: FontWeight.w900,
                                color: Color(0xFFFFD54F),
                              ),
                            ),
                            Text(
                              formatAmount(_periodTotal),
                              style: const TextStyle(
                                fontSize: 46,
                                fontWeight: FontWeight.w900,
                                color: Color(0xFFFFF176),
                                shadows: [
                                  Shadow(
                                    color: Color(0x66000000),
                                    blurRadius: 6,
                                    offset: Offset(0, 2),
                                  ),
                                ],
                              ),
                            ),
                            const Text(
                              ' 元',
                              style: TextStyle(
                                fontSize: 22,
                                fontWeight: FontWeight.bold,
                                color: Color(0xFFFFE082),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        '共 ${_filteredRecords.length} 天 · $_periodTxCount 笔收入',
                        style: const TextStyle(
                          fontSize: 14,
                          color: Color(0xFFFFECB3),
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      if (_comparisonText != null) ...[
                        const SizedBox(height: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: _comparisonIsUp
                                ? const Color(0xFFFFD54F)
                                : Colors.black.withOpacity(0.28),
                            borderRadius: BorderRadius.circular(14),
                          ),
                          child: Text(
                            _comparisonText!,
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.bold,
                              color: _comparisonIsUp
                                  ? const Color(0xFF8B0000)
                                  : const Color(0xFFFFE082),
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildGranularityTab(String label, _IncomeGranularity g) {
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
