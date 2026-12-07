import 'package:flutter/material.dart';
import '../models/record.dart';
import '../models/vegetable.dart';
import '../services/export_service.dart';
import '../services/sound_service.dart';
import '../services/storage_service.dart';
import '../services/vegetable_service.dart';
import '../utils/format.dart';
import '../utils/lunar_helper.dart';
import '../widgets/vegetable_avatar.dart';

class HistoryScreen extends StatefulWidget {
  const HistoryScreen({super.key});

  @override
  State<HistoryScreen> createState() => _HistoryScreenState();
}

class _HistoryScreenState extends State<HistoryScreen> {
  List<DailyRecord> _records = [];
  List<VegetableInfo> _displayVegetables = [];
  Map<String, VegetableInfo> _vegetableMap = {};
  double _grandTotal = 0;
  Map<String, double> _totalsByVegetable = {};
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _loadRecords();
  }

  Future<void> _loadRecords() async {
    final configured = await VegetableService.getVegetables();
    final records = await StorageService.getAllRecords();

    final vegList = List<VegetableInfo>.from(configured);
    final seen = vegList.map((v) => v.name).toSet();

    for (final record in records) {
      for (final entry in record.amounts.entries) {
        if (entry.value > 0 && seen.add(entry.key)) {
          vegList.add(VegetableConfig.fallbackForName(entry.key));
        }
      }
    }

    var totalCents = 0;
    final vegCents = <String, int>{
      for (final v in vegList) v.name: 0,
    };

    for (final record in records) {
      for (final v in vegList) {
        final cents = amountToCents(record.getVegetableAmount(v.name));
        vegCents[v.name] = (vegCents[v.name] ?? 0) + cents;
        totalCents += cents;
      }
    }

    if (!mounted) return;
    setState(() {
      _records = records;
      _displayVegetables = vegList;
      _vegetableMap = {for (final v in vegList) v.name: v};
      _grandTotal = centsToAmount(totalCents);
      _totalsByVegetable = {
        for (final entry in vegCents.entries)
          entry.key: centsToAmount(entry.value),
      };
      _isLoading = false;
    });
  }

  String _formatDate(String dateStr) {
    final date = DateTime.parse(dateStr);
    return '${date.year}年${date.month}月${date.day}日';
  }

  String _getLunarDate(String dateStr) {
    final date = DateTime.parse(dateStr);
    return LunarHelper.getLunarDate(date);
  }

  bool _isToday(String dateStr) {
    return dateStr == formatDateKey(DateTime.now());
  }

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
                            '${_formatDate(record.date)} 明细',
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
                                    await _loadRecords();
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
      appBar: AppBar(
        title: const Text(
          '历史记录',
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
          : Column(
              children: [
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(20),
                  color: Colors.green,
                  child: Column(
                    children: [
                      const Text(
                        '累计总收入',
                        style: TextStyle(fontSize: 18, color: Colors.white70),
                      ),
                      const SizedBox(height: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 32,
                          vertical: 12,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(30),
                        ),
                        child: Text(
                          '${formatAmount(_grandTotal)} 元',
                          style: const TextStyle(
                            fontSize: 38,
                            fontWeight: FontWeight.w900,
                            color: Colors.green,
                          ),
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        '共 ${_records.length} 天有记录',
                        style: const TextStyle(
                          fontSize: 14,
                          color: Colors.white70,
                        ),
                      ),
                      const SizedBox(height: 12),
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 8,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.white.withOpacity(0.2),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Wrap(
                          alignment: WrapAlignment.spaceEvenly,
                          spacing: 14,
                          runSpacing: 8,
                          children: _displayVegetables
                              .map(
                                (v) => _buildTotalItem(
                                  v.name,
                                  _totalsByVegetable[v.name] ?? 0,
                                ),
                              )
                              .toList(),
                        ),
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: _records.isEmpty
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
                                '暂无历史记录',
                                style: TextStyle(
                                  fontSize: 18,
                                  color: Colors.grey.shade600,
                                ),
                              ),
                            ],
                          ),
                        )
                      : ListView.builder(
                          padding: const EdgeInsets.all(16),
                          itemCount: _records.length,
                          itemBuilder: (context, index) {
                            return _buildDayCard(_records[index]);
                          },
                        ),
                ),
              ],
            ),
    );
  }

  Widget _buildDayCard(DailyRecord record) {
    final isToday = _isToday(record.date);
    final hasRecord = record.total > 0;

    // 每日卡片展示：优先展示当天有金额的菜品，加上当前配置的菜品（按 3 列分行）
    final cardVegs = <VegetableInfo>[];
    final seen = <String>{};
    for (final v in _displayVegetables) {
      final amt = record.getVegetableAmount(v.name);
      if (amt > 0 || cardVegs.length < 5) {
        if (seen.add(v.name)) {
          cardVegs.add(v);
        }
      }
    }

    final rows = <List<VegetableInfo>>[];
    for (var i = 0; i < cardVegs.length; i += 3) {
      final end = (i + 3).clamp(0, cardVegs.length);
      rows.add(cardVegs.sublist(i, end));
    }

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: isToday ? Border.all(color: Colors.green, width: 2.5) : null,
        boxShadow: [
          BoxShadow(
            color: hasRecord
                ? Colors.green.withOpacity(0.15)
                : Colors.black.withOpacity(0.08),
            blurRadius: hasRecord ? 10 : 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          onTap: () => _showDayTransactions(record),
          child: Column(
            children: [
              // 头部
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(14),
                color: hasRecord
                    ? (isToday ? Colors.green : Colors.green.shade50)
                    : Colors.grey.shade50,
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Expanded(
                      child: Row(
                        children: [
                          if (isToday)
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 2,
                              ),
                              margin: const EdgeInsets.only(right: 6),
                              decoration: BoxDecoration(
                                color: Colors.white,
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: const Text(
                                '今天',
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.bold,
                                  color: Colors.green,
                                ),
                              ),
                            ),
                          Icon(
                            Icons.calendar_today,
                            size: 18,
                            color: hasRecord
                                ? (isToday ? Colors.white : Colors.green)
                                : Colors.grey,
                          ),
                          const SizedBox(width: 8),
                          Flexible(
                            child: Text(
                              _formatDate(record.date),
                              style: TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.bold,
                                color: hasRecord
                                    ? (isToday
                                        ? Colors.white
                                        : Colors.green.shade700)
                                    : Colors.grey,
                              ),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Text(
                      '${formatAmount(record.total)} 元',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w900,
                        color: hasRecord
                            ? (isToday ? Colors.white : Colors.green.shade700)
                            : Colors.grey,
                      ),
                    ),
                  ],
                ),
              ),
              // 农历和菜品明细
              Container(
                width: double.infinity,
                padding: const EdgeInsets.fromLTRB(14, 8, 14, 14),
                color: Colors.white,
                child: Column(
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          _getLunarDate(record.date),
                          style: TextStyle(
                            fontSize: 13,
                            color: Colors.grey.shade500,
                          ),
                        ),
                        Text(
                          '点此查看/删除明细 ›',
                          style: TextStyle(
                            fontSize: 12,
                            color: Colors.green.shade600,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    for (var r = 0; r < rows.length; r++) ...[
                      if (r > 0) const SizedBox(height: 6),
                      Row(
                        children: [
                          for (var i = 0; i < rows[r].length; i++) ...[
                            if (i > 0) const SizedBox(width: 6),
                            _buildVegetableItem(
                              rows[r][i],
                              record.getVegetableAmount(rows[r][i].name),
                            ),
                          ],
                        ],
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildTotalItem(String name, double amount) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          name,
          style: const TextStyle(fontSize: 12, color: Colors.white70),
        ),
        const SizedBox(height: 2),
        Text(
          formatAmount(amount),
          style: const TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w900,
            color: Colors.white,
          ),
        ),
      ],
    );
  }

  Widget _buildVegetableItem(VegetableInfo veg, double amount) {
    final hasAmount = amount > 0;
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 4),
        decoration: BoxDecoration(
          color: hasAmount ? Colors.green.shade50 : Colors.grey.shade100,
          borderRadius: BorderRadius.circular(8),
        ),
        child: Column(
          children: [
            VegetableAvatar(
              vegetable: veg,
              size: 36,
              borderColor:
                  hasAmount ? Colors.green.shade300 : Colors.grey.shade300,
              borderWidth: 1.5,
            ),
            const SizedBox(height: 2),
            Text(
              veg.name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 12,
                fontWeight: hasAmount ? FontWeight.bold : FontWeight.normal,
                color: hasAmount ? Colors.green.shade700 : Colors.grey,
              ),
            ),
            const SizedBox(height: 1),
            Text(
              formatAmount(amount),
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w900,
                color: hasAmount ? Colors.green : Colors.grey,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
