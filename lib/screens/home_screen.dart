import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../models/record.dart';
import '../models/vegetable.dart';
import '../services/export_service.dart';
import '../services/sound_service.dart';
import '../services/speech_service.dart';
import '../services/storage_service.dart';
import '../services/update_service.dart';
import '../services/vegetable_service.dart';
import '../utils/format.dart';
import '../widgets/numpad.dart';
import '../widgets/update_dialog.dart';
import '../widgets/vegetable_avatar.dart';
import 'history_screen.dart';
import 'import_screen.dart';
import 'vegetable_detail.dart';
import 'vegetable_manage_screen.dart';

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
  List<VegetableInfo> _vegetables = [];
  Map<String, VegetableInfo> _vegetableMap = {};
  Map<String, int> _dayCounts = {};
  DailyRecord? _dayRecord;
  bool _isLoading = true;
  bool _isSaving = false;

  // 顶部悬浮提示栏状态（独立 Timer 保证自动消失，不遮挡菜品卡片、输入框与底部键盘）
  Timer? _noticeTimer;
  String? _noticeMessage;
  bool _noticeIsWarning = false;
  String? _noticeActionLabel;
  VoidCallback? _noticeAction;

  // 应用内升级状态
  String _appVersion = UpdateService.fallbackVersionName;
  AppReleaseInfo? _availableRelease;
  bool _isCheckingUpdate = false;
  Timer? _autoCheckUpdateTimer;

  bool get _isViewingToday =>
      formatDateKey(_activeDate) == formatDateKey(DateTime.now());

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    SoundService.init();
    SpeechService.init();
    UpdateService.initListener();
    _loadData();
    _initUpdateCheck();
  }

  @override
  void dispose() {
    _noticeTimer?.cancel();
    _autoCheckUpdateTimer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  Future<void> _initUpdateCheck() async {
    final version = await UpdateService.getCurrentVersionName();
    if (mounted) {
      setState(() => _appVersion = version);
    }
    _autoCheckUpdateTimer = Timer(const Duration(milliseconds: 1500), () {
      _checkUpdateSilently();
    });
  }

  Future<void> _checkUpdateSilently() async {
    if (!mounted || _isCheckingUpdate) return;
    final result = await UpdateService.checkForUpdate(manual: false);
    if (!mounted) return;
    if (result.hasUpdate && result.release != null) {
      setState(() {
        _appVersion = result.currentVersion;
        _availableRelease = result.release;
      });
      await _openUpdateDialog(result.release!, allowIgnore: true);
    }
  }

  Future<void> _checkUpdateManual() async {
    final dlState = UpdateService.downloadState.value;
    if ((dlState.isActive || dlState.status == UpdateDownloadStatus.done) &&
        dlState.release != null) {
      await _openUpdateDialog(dlState.release!, allowIgnore: false);
      return;
    }

    if (_isCheckingUpdate) return;
    setState(() => _isCheckingUpdate = true);
    _showFloatingNotice(
      message: '正在检查新版本...',
      duration: const Duration(seconds: 6),
    );

    final result = await UpdateService.checkForUpdate(manual: true);
    if (!mounted) return;
    setState(() {
      _isCheckingUpdate = false;
      _appVersion = result.currentVersion;
      if (result.hasUpdate) {
        _availableRelease = result.release;
      }
    });

    switch (result.status) {
      case UpdateCheckStatus.hasUpdate:
        _hideFloatingNotice();
        if (result.release != null) {
          await _openUpdateDialog(result.release!, allowIgnore: false);
        }
        break;
      case UpdateCheckStatus.upToDate:
        _showFloatingNotice(
          message: '当前已是最新版本 v${result.currentVersion}',
          duration: const Duration(milliseconds: 1800),
        );
        break;
      case UpdateCheckStatus.unsupportedPlatform:
        _showFloatingNotice(
          message: '应用内升级仅支持安卓手机',
          isWarning: true,
          duration: const Duration(milliseconds: 1800),
        );
        break;
      case UpdateCheckStatus.error:
        _showFloatingNotice(
          message: result.errorMessage ?? '检查更新失败，请稍后再试',
          isWarning: true,
          duration: const Duration(milliseconds: 2200),
        );
        break;
      case UpdateCheckStatus.ignored:
      case UpdateCheckStatus.throttled:
        break;
    }
  }

  Future<void> _openUpdateDialog(
    AppReleaseInfo release, {
    required bool allowIgnore,
  }) async {
    await UpdateDialog.show(
      context,
      release: release,
      currentVersion: _appVersion,
      allowIgnore: allowIgnore,
      onMovedToBackground: () {
        _showFloatingNotice(
          message: '已切到后台下载，可在通知栏查看进度',
          duration: const Duration(milliseconds: 2200),
        );
      },
    );
  }

  void _showFloatingNotice({
    required String message,
    bool isWarning = false,
    String? actionLabel,
    VoidCallback? onAction,
    Duration duration = const Duration(milliseconds: 1500),
  }) {
    _noticeTimer?.cancel();
    if (!mounted) return;
    setState(() {
      _noticeMessage = message;
      _noticeIsWarning = isWarning;
      _noticeActionLabel = actionLabel;
      _noticeAction = onAction;
    });
    _noticeTimer = Timer(duration, _hideFloatingNotice);
  }

  void _hideFloatingNotice() {
    _noticeTimer?.cancel();
    if (!mounted || _noticeMessage == null) return;
    setState(() {
      _noticeMessage = null;
      _noticeActionLabel = null;
      _noticeAction = null;
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      final nowKey = formatDateKey(DateTime.now());
      if (nowKey != _lastTodayKey) {
        _lastTodayKey = nowKey;
        _activeDate = DateTime.now();
        _loadData();
      }
    }
  }

  Future<void> _loadData() async {
    final allVegetables = await VegetableService.getVegetables();
    final visibleVegetables = allVegetables.where((v) => !v.hidden).toList();
    final dateKey = formatDateKey(_activeDate);
    final dayTxs = await StorageService.getTransactionsByDate(dateKey);
    final record = await StorageService.getRecordByDate(dateKey);

    final counts = <String, int>{};
    for (final t in dayTxs) {
      counts[t.vegetable] = (counts[t.vegetable] ?? 0) + 1;
    }

    if (!mounted) return;
    setState(() {
      _vegetables = visibleVegetables;
      _vegetableMap = {for (final v in allVegetables) v.name: v};
      _dayCounts = counts;
      if (_selectedVegetable.isNotEmpty &&
          !visibleVegetables.any((v) => v.name == _selectedVegetable)) {
        _selectedVegetable = '';
      }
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
      _showFloatingNotice(
        message: '请先点选一种菜品再记账',
        isWarning: true,
        duration: const Duration(milliseconds: 1300),
      );
      return;
    }

    final amount = double.tryParse(_inputValue) ?? 0;
    if (amount <= 0) {
      SoundService.playError();
      _showFloatingNotice(
        message: '请输入大于 0 的金额',
        isWarning: true,
        duration: const Duration(milliseconds: 1200),
      );
      return;
    }

    if (isSingleAmountExceeded(amount)) {
      SoundService.playError();
      setState(() {
        _inputValue = '0';
      });
      _showFloatingNotice(
        message: '数据错误，请重新输入',
        isWarning: true,
        duration: const Duration(milliseconds: 1800),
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
      await _loadData();

      SoundService.playSuccess();
      SpeechService.speakAmount(amount);

      if (!mounted) return;
      setState(() {
        _inputValue = '0';
        _selectedVegetable = '';
      });

      _showFloatingNotice(
        message: '$vegetable +${formatAmount(amount)} 元',
        actionLabel: '撤销',
        duration: const Duration(milliseconds: 1600),
        onAction: () async {
          SoundService.playDelete();
          _hideFloatingNotice();
          await StorageService.deleteTransaction(transaction.id);
          await _loadData();
          if (!mounted) return;
          _showFloatingNotice(
            message: '已撤销：$vegetable ${formatAmount(amount)} 元',
            isWarning: true,
            duration: const Duration(milliseconds: 1300),
          );
        },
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
      await _loadData();
    }
  }

  void _resetToToday() {
    setState(() {
      _activeDate = DateTime.now();
    });
    _loadData();
  }

  Future<void> _navigateToDetail(String vegetable) async {
    _hideFloatingNotice();
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => VegetableDetailScreen(vegetable: vegetable),
      ),
    );
    await _loadData();
  }

  Future<void> _navigateToManageVegetables() async {
    _hideFloatingNotice();
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (context) => const VegetableManageScreen()),
    );
    await _loadData();
  }

  Future<void> _navigateToHistory() async {
    _hideFloatingNotice();
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (context) => const HistoryScreen()),
    );
    await _loadData();
  }

  Future<void> _navigateToImport() async {
    _hideFloatingNotice();
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (context) => const ImportScreen()),
    );
    await _loadData();
  }

  String _cleanErrorMessage(Object error) {
    final text = error.toString();
    const prefix = 'Exception: ';
    return text.startsWith(prefix) ? text.substring(prefix.length) : text;
  }

  Future<void> _saveJsonToPhoneStorage() async {
    try {
      final result = await ExportService.saveJsonToPhoneStorage();
      if (!mounted) return;
      if (result == null) {
        _showFloatingNotice(
          message: '已取消保存',
          duration: const Duration(milliseconds: 1300),
        );
        return;
      }

      SoundService.playSuccess();
      await showDialog<void>(
        context: context,
        builder: (dialogContext) {
          final hintText = result.savedToDownloads
              ? '可在手机「文件管理」→「下载」→「瓜菜宝」中查看，换新手机时也可通过“导入备份数据 → 选择 JSON 文件导入”直接恢复。'
              : '可在刚选择的文件夹中查看，换新手机时也可通过“导入备份数据 → 选择 JSON 文件导入”直接恢复。';
          return AlertDialog(
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(18),
            ),
            title: Row(
              children: [
                Icon(
                  Icons.check_circle_rounded,
                  color: Colors.green.shade700,
                  size: 28,
                ),
                const SizedBox(width: 8),
                const Expanded(
                  child: Text(
                    '账本已保存到手机',
                    style: TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ],
            ),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    '共导出 ${result.recordCount} 条记账记录（JSON 格式）。',
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: Colors.green.shade50,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: Colors.green.shade200),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '保存位置：',
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.bold,
                            color: Colors.green.shade800,
                          ),
                        ),
                        const SizedBox(height: 4),
                        SelectableText(
                          result.displayPath,
                          style: TextStyle(
                            fontSize: 14,
                            color: Colors.green.shade900,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    hintText,
                    style: TextStyle(
                      fontSize: 14,
                      color: Colors.grey.shade700,
                      height: 1.4,
                    ),
                  ),
                ],
              ),
            ),
            actions: [
              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  onPressed: () => Navigator.pop(dialogContext),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.green,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  child: const Text(
                    '知道了',
                    style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
                  ),
                ),
              ),
            ],
          );
        },
      );
    } catch (e) {
      if (!mounted) return;
      SoundService.playError();
      _showFloatingNotice(
        message: '保存失败：${_cleanErrorMessage(e)}',
        isWarning: true,
        duration: const Duration(milliseconds: 2200),
      );
    }
  }

  Future<void> _showBackupSheet() async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (sheetContext) {
        return SafeArea(
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxHeight: MediaQuery.sizeOf(sheetContext).height * 0.84,
            ),
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      const SizedBox(width: 40),
                      const Expanded(
                        child: Text(
                          '数据备份与导入',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 19,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                      IconButton(
                        onPressed: () => Navigator.pop(sheetContext),
                        icon: const Icon(Icons.close),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                // 区块 1：备份导出
                Row(
                  children: [
                    Icon(Icons.upload_rounded,
                        color: Colors.green.shade700, size: 18),
                    const SizedBox(width: 6),
                    Text(
                      '备份导出（保存到手机或别处）',
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.bold,
                        color: Colors.green.shade800,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Container(
                  decoration: BoxDecoration(
                    color: Colors.green.shade50,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: Colors.green.shade200),
                  ),
                  child: Column(
                    children: [
                      ListTile(
                        leading:
                            Icon(Icons.copy, color: Colors.green.shade700),
                        title: const Text(
                          '复制备份文本（推荐）',
                          style: TextStyle(
                              fontSize: 16, fontWeight: FontWeight.w600),
                        ),
                        subtitle: const Text('复制后可发微信保存，或在新手机一键导入'),
                        onTap: () async {
                          Navigator.pop(sheetContext);
                          try {
                            final count =
                                await ExportService.copyJsonToClipboard();
                            if (!mounted) return;
                            _showFloatingNotice(
                              message: '已复制 $count 条记录到剪贴板',
                            );
                          } catch (e) {
                            if (!mounted) return;
                            _showFloatingNotice(
                              message: '备份失败：$e',
                              isWarning: true,
                            );
                          }
                        },
                      ),
                      Divider(height: 1, color: Colors.green.shade200),
                      ListTile(
                        leading: Icon(Icons.save_alt_rounded,
                            color: Colors.green.shade700),
                        title: const Text(
                          '保存到手机存储（JSON）',
                          style: TextStyle(
                              fontSize: 16, fontWeight: FontWeight.w600),
                        ),
                        subtitle: const Text('导出完整账本文件到手机“下载/瓜菜宝”文件夹'),
                        onTap: () {
                          Navigator.pop(sheetContext);
                          _saveJsonToPhoneStorage();
                        },
                      ),
                      Divider(height: 1, color: Colors.green.shade200),
                      ListTile(
                        leading:
                            Icon(Icons.share, color: Colors.green.shade700),
                        title: const Text(
                          '分享备份文件（JSON）',
                          style: TextStyle(
                              fontSize: 16, fontWeight: FontWeight.w600),
                        ),
                        subtitle: const Text('发送完整数据文件给家人或存档'),
                        onTap: () async {
                          Navigator.pop(sheetContext);
                          try {
                            await ExportService.shareJson();
                          } catch (e) {
                            if (!mounted) return;
                            _showFloatingNotice(
                              message: '分享失败：$e',
                              isWarning: true,
                            );
                          }
                        },
                      ),
                      Divider(height: 1, color: Colors.green.shade200),
                      ListTile(
                        leading: Icon(Icons.table_chart,
                            color: Colors.green.shade700),
                        title: const Text(
                          '导出表格（CSV）',
                          style: TextStyle(
                              fontSize: 16, fontWeight: FontWeight.w600),
                        ),
                        subtitle: const Text('可用 Excel / WPS 打开查看每日汇总'),
                        onTap: () async {
                          Navigator.pop(sheetContext);
                          try {
                            await ExportService.exportAndShareCsv();
                          } catch (e) {
                            if (!mounted) return;
                            _showFloatingNotice(
                              message: '导出失败：$e',
                              isWarning: true,
                            );
                          }
                        },
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                // 区块 2：恢复导入
                Row(
                  children: [
                    Icon(Icons.download_rounded,
                        color: Colors.blue.shade700, size: 18),
                    const SizedBox(width: 6),
                    Text(
                      '恢复导入（从别处导回）',
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.bold,
                        color: Colors.blue.shade800,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Container(
                  decoration: BoxDecoration(
                    color: Colors.blue.shade50,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: Colors.blue.shade200),
                  ),
                  child: ListTile(
                    leading: Icon(Icons.folder_open_rounded,
                        color: Colors.blue.shade700),
                    title: const Text(
                      '导入备份数据',
                      style: TextStyle(
                          fontSize: 16, fontWeight: FontWeight.w600),
                    ),
                    subtitle: const Text('支持一键剪贴板、选择 JSON 文件、手动粘贴'),
                    trailing: Icon(Icons.chevron_right,
                        color: Colors.blue.shade400),
                    onTap: () {
                      Navigator.pop(sheetContext);
                      _navigateToImport();
                    },
                  ),
                ),
                const SizedBox(height: 16),
                // 区块 3：软件升级
                Row(
                  children: [
                    Icon(Icons.system_update_rounded,
                        color: Colors.orange.shade700, size: 18),
                    const SizedBox(width: 6),
                    Text(
                      '软件升级（当前版本 v$_appVersion）',
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.bold,
                        color: Colors.orange.shade800,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Container(
                  decoration: BoxDecoration(
                    color: Colors.orange.shade50,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: Colors.orange.shade200),
                  ),
                  child: ListTile(
                    leading: Icon(Icons.new_releases_outlined,
                        color: Colors.orange.shade700),
                    title: Text(
                      _availableRelease != null
                          ? '发现新版本 v${_availableRelease!.versionName}'
                          : '检查新版本',
                      style: const TextStyle(
                          fontSize: 16, fontWeight: FontWeight.w600),
                    ),
                    subtitle: Text(
                      _availableRelease != null
                          ? '点击立即下载安装，支持后台升级'
                          : '从 GitHub 检测最新安装包，支持后台升级',
                    ),
                    trailing: Icon(Icons.chevron_right,
                        color: Colors.orange.shade400),
                    onTap: () {
                      Navigator.pop(sheetContext);
                      _checkUpdateManual();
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
  }

  Future<void> _showDayTransactionsSheet() async {
    final dateKey = formatDateKey(_activeDate);
    final transactions = await StorageService.getTransactionsByDate(dateKey);
    if (!mounted) return;

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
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
                              final vegInfo = _vegetableMap[t.vegetable] ??
                                  VegetableConfig.fallbackForName(t.vegetable);
                              final time = DateTime.fromMillisecondsSinceEpoch(
                                t.timestamp,
                              );
                              final timeStr =
                                  '${time.hour.toString().padLeft(2, '0')}:${time.minute.toString().padLeft(2, '0')}';
                              return ListTile(
                                contentPadding: const EdgeInsets.symmetric(
                                  horizontal: 4,
                                ),
                                horizontalTitleGap: 10,
                                leading: VegetableAvatar(
                                  vegetable: vegInfo,
                                  size: 40,
                                ),
                                title: FittedBox(
                                  fit: BoxFit.scaleDown,
                                  alignment: Alignment.centerLeft,
                                  child: Text(
                                    '${t.vegetable}  ${formatAmount(t.amount)}元',
                                    maxLines: 1,
                                    style: const TextStyle(
                                      fontSize: 17,
                                      fontWeight: FontWeight.bold,
                                    ),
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

  /// 固定 3x3 九宫格（全部显示、不滑动，不足 9 个留空位）
  Widget _buildVegetableGrid({
    required double cardHeight,
    required bool isCompactHeight,
    required bool isCompactWidth,
  }) {
    final slots = List<VegetableInfo?>.generate(
      9,
      (i) => i < _vegetables.length ? _vegetables[i] : null,
    );
    final rowGap = isCompactHeight ? 4.0 : 6.0;
    final horizontalPad = isCompactWidth ? 7.0 : 10.0;

    return Container(
      padding: EdgeInsets.fromLTRB(
        horizontalPad,
        isCompactHeight ? 5 : 8,
        horizontalPad,
        isCompactHeight ? 4 : 6,
      ),
      color: Colors.grey.shade100,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (var r = 0; r < 3; r++) ...[
            if (r > 0) SizedBox(height: rowGap),
            Row(
              children: [
                for (var c = 0; c < 3; c++)
                  slots[r * 3 + c] != null
                      ? _buildVegetableCard(
                          slots[r * 3 + c]!,
                          cardHeight: cardHeight,
                          isCompactWidth: isCompactWidth,
                        )
                      : _buildEmptySlot(cardHeight: cardHeight),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildEmptySlot({required double cardHeight}) {
    return Expanded(
      child: Container(
        height: cardHeight,
        margin: const EdgeInsets.symmetric(horizontal: 3),
        decoration: BoxDecoration(
          color: Colors.grey.shade200.withOpacity(0.45),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: Colors.grey.shade300.withOpacity(0.55),
            width: 1,
          ),
        ),
      ),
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
    final topInset = MediaQuery.paddingOf(context).top;

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: Brightness.light,
        statusBarBrightness: Brightness.dark,
        systemNavigationBarColor: Colors.grey.shade100,
        systemNavigationBarIconBrightness: Brightness.dark,
      ),
      child: Scaffold(
        backgroundColor: Colors.grey.shade100,
        body: Stack(
          children: [
            SafeArea(
              top: false,
              bottom: true,
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final contentHeight =
                      (constraints.maxHeight - topInset).clamp(320.0, 2000.0);
                  final isCompactHeight = contentHeight < 680;
                  final isCompactWidth = constraints.maxWidth < 360;
                  final cardHeight = (contentHeight * 0.094).clamp(56.0, 72.0);
                  final headerHPadding = isCompactWidth ? 10.0 : 12.0;

                  return Column(
                    children: [
                      // 顶部导航 + 日期 + 当日合计（绿色背景自然延伸到状态栏）
                      Container(
                        width: double.infinity,
                        padding: EdgeInsets.fromLTRB(
                          headerHPadding,
                          topInset + (isCompactHeight ? 5 : 8),
                          headerHPadding,
                          isCompactHeight ? 7 : 10,
                        ),
                        color: Colors.green,
                        child: Column(
                          children: [
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Flexible(
                                  child: FittedBox(
                                    fit: BoxFit.scaleDown,
                                    alignment: Alignment.centerLeft,
                                    child: _buildTitleArea(
                                      isCompactWidth: isCompactWidth,
                                    ),
                                  ),
                                ),
                                SizedBox(width: isCompactWidth ? 6 : 8),
                                Flexible(
                                  flex: 2,
                                  child: FittedBox(
                                    fit: BoxFit.scaleDown,
                                    alignment: Alignment.centerRight,
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        _buildTopBarItem(
                                          Icons.cloud_sync_outlined,
                                          '备份',
                                          _showBackupSheet,
                                          isCompactWidth: isCompactWidth,
                                        ),
                                        SizedBox(width: isCompactWidth ? 4 : 8),
                                        _buildTopBarItem(
                                          Icons.eco_outlined,
                                          '菜品',
                                          _navigateToManageVegetables,
                                          isCompactWidth: isCompactWidth,
                                        ),
                                        SizedBox(width: isCompactWidth ? 4 : 8),
                                        _buildTopBarItem(
                                          Icons.analytics_outlined,
                                          '总收入',
                                          _navigateToHistory,
                                          isCompactWidth: isCompactWidth,
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            SizedBox(height: isCompactHeight ? 6 : 8),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Flexible(
                                  child: FittedBox(
                                    fit: BoxFit.scaleDown,
                                    alignment: Alignment.centerLeft,
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        InkWell(
                                          onTap: _pickActiveDate,
                                          borderRadius:
                                              BorderRadius.circular(12),
                                          child: Container(
                                            padding: EdgeInsets.symmetric(
                                              horizontal:
                                                  isCompactWidth ? 8 : 10,
                                              vertical:
                                                  isCompactHeight ? 4 : 5,
                                            ),
                                            decoration: BoxDecoration(
                                              color: _isViewingToday
                                                  ? Colors.white
                                                      .withOpacity(0.18)
                                                  : Colors.amber.shade700,
                                              borderRadius:
                                                  BorderRadius.circular(12),
                                            ),
                                            child: Row(
                                              mainAxisSize: MainAxisSize.min,
                                              children: [
                                                const Icon(
                                                  Icons.calendar_today,
                                                  size: 14,
                                                  color: Colors.white,
                                                ),
                                                const SizedBox(width: 4),
                                                Text(
                                                  _isViewingToday
                                                      ? _formattedActiveDate
                                                      : '补记 $_formattedActiveDate',
                                                  style: TextStyle(
                                                    fontSize: isCompactWidth
                                                        ? 13
                                                        : 14,
                                                    color: Colors.white,
                                                    fontWeight: FontWeight.w600,
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ),
                                        ),
                                        if (!_isViewingToday) ...[
                                          const SizedBox(width: 4),
                                          TextButton(
                                            onPressed: _resetToToday,
                                            style: TextButton.styleFrom(
                                              foregroundColor:
                                                  Colors.yellow.shade200,
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                horizontal: 6,
                                              ),
                                              minimumSize: Size.zero,
                                              tapTargetSize:
                                                  MaterialTapTargetSize
                                                      .shrinkWrap,
                                            ),
                                            child: const Text(
                                              '回今天',
                                              style: TextStyle(
                                                fontSize: 13,
                                                fontWeight: FontWeight.bold,
                                              ),
                                            ),
                                          ),
                                        ],
                                      ],
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 6),
                                Flexible(
                                  child: FittedBox(
                                    fit: BoxFit.scaleDown,
                                    alignment: Alignment.centerRight,
                                    child: GestureDetector(
                                      onTap: _showDayTransactionsSheet,
                                      child: Container(
                                        padding: EdgeInsets.fromLTRB(
                                          isCompactWidth ? 7 : 8,
                                          isCompactHeight ? 4 : 5,
                                          isCompactWidth ? 8 : 10,
                                          isCompactHeight ? 4 : 5,
                                        ),
                                        decoration: BoxDecoration(
                                          gradient: const LinearGradient(
                                            begin: Alignment.topLeft,
                                            end: Alignment.bottomRight,
                                            colors: [
                                              Color(0xFFE53935),
                                              Color(0xFFB71C1C),
                                            ],
                                          ),
                                          borderRadius:
                                              BorderRadius.circular(20),
                                          border: Border.all(
                                            color: const Color(0xFFFFD54F),
                                            width: 2,
                                          ),
                                          boxShadow: [
                                            BoxShadow(
                                              color: const Color(0xFFFFB300)
                                                  .withOpacity(0.35),
                                              blurRadius: 8,
                                              offset: const Offset(0, 2),
                                            ),
                                          ],
                                        ),
                                        child: Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            Container(
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                horizontal: 6,
                                                vertical: 2,
                                              ),
                                              decoration: BoxDecoration(
                                                color: const Color(0xFFFFD54F),
                                                borderRadius:
                                                    BorderRadius.circular(10),
                                              ),
                                              child: Text(
                                                _isViewingToday ? '今日' : '当日',
                                                style: const TextStyle(
                                                  fontSize: 12,
                                                  fontWeight: FontWeight.w900,
                                                  color: Color(0xFF8B0000),
                                                ),
                                              ),
                                            ),
                                            const SizedBox(width: 5),
                                            Text(
                                              '¥${formatAmount(total)}',
                                              style: TextStyle(
                                                fontSize:
                                                    isCompactWidth ? 19 : 21,
                                                fontWeight: FontWeight.w900,
                                                color: const Color(0xFFFFF176),
                                                shadows: const [
                                                  Shadow(
                                                    color: Color(0x55000000),
                                                    blurRadius: 4,
                                                    offset: Offset(0, 1),
                                                  ),
                                                ],
                                              ),
                                            ),
                                            const SizedBox(width: 2),
                                            const Icon(
                                              Icons.chevron_right,
                                              size: 18,
                                              color: Color(0xFFFFD54F),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),

                      // 动态菜品大卡片区
                      _buildVegetableGrid(
                        cardHeight: cardHeight,
                        isCompactHeight: isCompactHeight,
                        isCompactWidth: isCompactWidth,
                      ),

                      // 当前输入金额显示栏
                      Container(
                        padding: EdgeInsets.symmetric(
                          horizontal: isCompactWidth ? 10 : 12,
                          vertical: isCompactHeight ? 4 : 6,
                        ),
                        color: Colors.white,
                        child: Row(
                          children: [
                            Expanded(
                              child: FittedBox(
                                fit: BoxFit.scaleDown,
                                child: Row(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    Text(
                                      _selectedVegetable.isEmpty
                                          ? '请先选菜：'
                                          : '$_selectedVegetable：',
                                      style: TextStyle(
                                        fontSize: isCompactHeight ? 15 : 16,
                                        fontWeight: FontWeight.bold,
                                        color: _selectedVegetable.isEmpty
                                            ? Colors.grey.shade600
                                            : Colors.black87,
                                      ),
                                    ),
                                    const SizedBox(width: 6),
                                    Container(
                                      constraints: BoxConstraints(
                                        minWidth: isCompactWidth ? 96 : 110,
                                      ),
                                      padding: EdgeInsets.symmetric(
                                        horizontal: isCompactWidth ? 12 : 14,
                                        vertical: isCompactHeight ? 3 : 5,
                                      ),
                                      decoration: BoxDecoration(
                                        color: Colors.green.shade50,
                                        borderRadius: BorderRadius.circular(8),
                                        border: Border.all(
                                          color: Colors.green,
                                          width: 2,
                                        ),
                                      ),
                                      child: Text(
                                        '$_inputValue 元',
                                        textAlign: TextAlign.center,
                                        style: TextStyle(
                                          fontSize: isCompactHeight ? 20 : 22,
                                          fontWeight: FontWeight.w900,
                                          color: Colors.green,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                            if (_selectedVegetable.isNotEmpty) ...[
                              const SizedBox(width: 6),
                              TextButton(
                                onPressed: () =>
                                    _navigateToDetail(_selectedVegetable),
                                style: TextButton.styleFrom(
                                  foregroundColor: Colors.blue.shade700,
                                  backgroundColor: Colors.blue.shade50,
                                  padding: EdgeInsets.symmetric(
                                    horizontal: isCompactWidth ? 8 : 10,
                                    vertical: isCompactHeight ? 4 : 6,
                                  ),
                                  minimumSize: Size.zero,
                                  tapTargetSize:
                                      MaterialTapTargetSize.shrinkWrap,
                                ),
                                child: const Text(
                                  '查明细',
                                  style: TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ),
                            ],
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
                  );
                },
              ),
            ),
            // 顶部悬浮提示栏（完全不遮挡菜品卡片、输入框与底部键盘）
            _buildFloatingNotice(),
          ],
        ),
      ),
    );
  }

  Widget _buildFloatingNotice() {
    final visible = _noticeMessage != null;
    final bgColor =
        _noticeIsWarning ? Colors.orange.shade800 : Colors.green.shade800;

    // 位于屏幕中部偏上（九宫格区域上方居中），既在视线中心又绝不遮挡下方输入金额栏和数字键盘
    return Align(
      alignment: const Alignment(0, -0.28),
      child: IgnorePointer(
        ignoring: !visible,
        child: AnimatedOpacity(
          opacity: visible ? 1.0 : 0.0,
          duration: const Duration(milliseconds: 160),
          child: AnimatedScale(
            scale: visible ? 1.0 : 0.92,
            duration: const Duration(milliseconds: 160),
            curve: Curves.easeOut,
            child: Container(
              margin: const EdgeInsets.symmetric(horizontal: 24),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              decoration: BoxDecoration(
                color: bgColor.withOpacity(0.95),
                borderRadius: BorderRadius.circular(24),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withOpacity(0.24),
                    blurRadius: 14,
                    offset: const Offset(0, 5),
                  ),
                ],
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    _noticeIsWarning
                        ? Icons.info_outline_rounded
                        : Icons.check_circle_rounded,
                    color: Colors.white,
                    size: 20,
                  ),
                  const SizedBox(width: 8),
                  Flexible(
                    child: Text(
                      _noticeMessage ?? '',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  if (_noticeAction != null && _noticeActionLabel != null) ...[
                    const SizedBox(width: 10),
                    Material(
                      color: Colors.white.withOpacity(0.22),
                      borderRadius: BorderRadius.circular(14),
                      child: InkWell(
                        onTap: _noticeAction,
                        borderRadius: BorderRadius.circular(14),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 4,
                          ),
                          child: Text(
                            _noticeActionLabel!,
                            style: TextStyle(
                              color: Colors.yellow.shade200,
                              fontSize: 15,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildTitleArea({bool isCompactWidth = false}) {
    return ValueListenableBuilder<UpdateDownloadState>(
      valueListenable: UpdateService.downloadState,
      builder: (context, dlState, _) {
        String? badgeText;
        if (dlState.isActive && dlState.isBackground) {
          badgeText =
              dlState.max > 0 ? '升级 ${dlState.percent}%' : '升级中...';
        } else if (dlState.status == UpdateDownloadStatus.done &&
            dlState.release != null) {
          badgeText = '待安装';
        } else if (_availableRelease != null) {
          badgeText = '有新版';
        }

        return InkWell(
          onTap: _checkUpdateManual,
          borderRadius: BorderRadius.circular(8),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                '瓜菜宝',
                style: TextStyle(
                  fontSize: isCompactWidth ? 18 : 20,
                  fontWeight: FontWeight.bold,
                  color: Colors.white,
                ),
              ),
              if (badgeText != null) ...[
                const SizedBox(width: 5),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFFD54F),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    badgeText,
                    style: const TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w900,
                      color: Color(0xFF8B0000),
                    ),
                  ),
                ),
              ],
            ],
          ),
        );
      },
    );
  }

  Widget _buildTopBarItem(
    IconData icon,
    String label,
    VoidCallback onTap, {
    bool isCompactWidth = false,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: Padding(
        padding: EdgeInsets.symmetric(
          horizontal: isCompactWidth ? 3 : 4,
          vertical: 4,
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, color: Colors.white, size: isCompactWidth ? 18 : 20),
            const SizedBox(width: 3),
            Text(
              label,
              style: TextStyle(
                color: Colors.white,
                fontSize: isCompactWidth ? 13 : 14,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildVegetableCard(
    VegetableInfo veg, {
    required double cardHeight,
    required bool isCompactWidth,
  }) {
    final amount = _getVegetableAmount(veg.name);
    final count = _dayCounts[veg.name] ?? 0;
    final hasAmount = amount > 0;
    final isSelected = _selectedVegetable == veg.name;
    final isCompactCard = cardHeight < 64;
    final avatarSize =
        (isCompactWidth && count >= 2) ? 20.0 : (isCompactCard ? 22.0 : 26.0);
    final amountBoxHeight = isCompactCard ? 24.0 : 28.0;

    return Expanded(
      child: GestureDetector(
        onTap: () => _selectVegetable(veg.name),
        onLongPress: () => _navigateToDetail(veg.name),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          height: cardHeight,
          margin: const EdgeInsets.symmetric(horizontal: 3),
          padding: EdgeInsets.fromLTRB(
            isCompactWidth ? 5 : 6,
            isCompactCard ? 4 : 5,
            isCompactWidth ? 5 : 6,
            isCompactCard ? 4 : 5,
          ),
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
          child: Column(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              // 上半行：小图标 + 菜名 + 紧凑多笔角标（行内物理隔离，绝不遮挡菜名）
              Row(
                children: [
                  VegetableAvatar(
                    vegetable: veg,
                    size: avatarSize,
                    borderColor:
                        isSelected ? Colors.green : Colors.grey.shade300,
                    borderWidth: 1.5,
                  ),
                  SizedBox(width: isCompactWidth ? 3 : 4),
                  Expanded(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Text(
                        veg.name,
                        maxLines: 1,
                        style: TextStyle(
                          fontSize: isCompactWidth ? 13.5 : 14,
                          fontWeight: FontWeight.bold,
                          color: isSelected
                              ? Colors.green.shade800
                              : Colors.black87,
                        ),
                      ),
                    ),
                  ),
                  if (count >= 2) ...[
                    const SizedBox(width: 2),
                    MediaQuery(
                      data: MediaQuery.of(context).copyWith(
                        textScaler: TextScaler.noScaling,
                      ),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 3.5,
                          vertical: 1,
                        ),
                        decoration: BoxDecoration(
                          color: isSelected
                              ? Colors.green.shade100
                              : Colors.orange.shade50,
                          borderRadius: BorderRadius.circular(5),
                          border: Border.all(
                            color: isSelected
                                ? Colors.green.shade300
                                : Colors.orange.shade200,
                            width: 0.8,
                          ),
                        ),
                        child: Text(
                          '$count笔',
                          style: TextStyle(
                            fontSize: 10,
                            height: 1.1,
                            fontWeight: FontWeight.bold,
                            color: isSelected
                                ? Colors.green.shade800
                                : Colors.orange.shade800,
                          ),
                        ),
                      ),
                    ),
                  ],
                ],
              ),
              // 下半行：占满整张卡片宽度的大号统一金额
              Container(
                width: double.infinity,
                height: amountBoxHeight,
                padding: const EdgeInsets.symmetric(horizontal: 4),
                decoration: BoxDecoration(
                  color: isSelected
                      ? Colors.green
                      : (hasAmount
                          ? Colors.green.shade50
                          : Colors.grey.shade100),
                  borderRadius: BorderRadius.circular(7),
                ),
                alignment: Alignment.center,
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    '${formatAmount(amount)}元',
                    maxLines: 1,
                    style: TextStyle(
                      fontSize: isCompactCard ? 15 : 16,
                      fontWeight: FontWeight.w900,
                      color: isSelected
                          ? Colors.white
                          : (hasAmount
                              ? Colors.green.shade800
                              : Colors.grey.shade600),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
