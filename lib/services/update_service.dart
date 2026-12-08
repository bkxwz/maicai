import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_app_update/azhon_app_update.dart';
import 'package:flutter_app_update/result_model.dart';
import 'package:flutter_app_update/update_model.dart';
import 'package:shared_preferences/shared_preferences.dart';

typedef HttpGetFn = Future<String> Function(Uri uri, Duration timeout);

/// GitHub Release 解析后的版本信息
class AppReleaseInfo {
  final String tagName;
  final String versionName;
  final String releaseNotes;
  final String apkName;
  final String downloadUrl;
  final int apkSizeBytes;
  final String? apkMd5;
  final String? publishedAt;

  const AppReleaseInfo({
    required this.tagName,
    required this.versionName,
    required this.releaseNotes,
    required this.apkName,
    required this.downloadUrl,
    required this.apkSizeBytes,
    this.apkMd5,
    this.publishedAt,
  });

  String get formattedSize {
    if (apkSizeBytes <= 0) return '未知大小';
    final mb = apkSizeBytes / (1024 * 1024);
    if (mb >= 1) {
      return '${mb.toStringAsFixed(1)} MB';
    }
    final kb = apkSizeBytes / 1024;
    return '${kb.toStringAsFixed(0)} KB';
  }

  /// 从 GitHub `/releases/latest` JSON 解析
  static AppReleaseInfo? fromGitHubReleaseJson(Map<String, dynamic> json) {
    final tag = (json['tag_name'] as String?)?.trim() ?? '';
    if (tag.isEmpty) return null;

    final versionName = UpdateService.normalizeVersion(tag);
    if (versionName.isEmpty) return null;

    final rawAssets = json['assets'];
    if (rawAssets is! List || rawAssets.isEmpty) return null;

    final apkAssets = <Map<String, dynamic>>[];
    for (final item in rawAssets) {
      if (item is Map<String, dynamic>) {
        final name = (item['name'] as String?) ?? '';
        final url = (item['browser_download_url'] as String?) ?? '';
        if (name.toLowerCase().endsWith('.apk') && url.isNotEmpty) {
          apkAssets.add(item);
        }
      }
    }
    if (apkAssets.isEmpty) return null;

    // 优先选择 release / arm64 安装包，兜底取第一个 .apk
    Map<String, dynamic> chosen = apkAssets.first;
    for (final asset in apkAssets) {
      final lower = ((asset['name'] as String?) ?? '').toLowerCase();
      if (lower.contains('release') && !lower.contains('debug')) {
        chosen = asset;
        break;
      }
    }

    final body = (json['body'] as String?)?.trim() ?? '';
    final apkMd5 = _extractMd5(body);
    final cleanedNotes = _cleanReleaseNotes(body);

    return AppReleaseInfo(
      tagName: tag,
      versionName: versionName,
      releaseNotes: cleanedNotes.isEmpty ? '优化使用体验，修复已知问题' : cleanedNotes,
      apkName: (chosen['name'] as String?)?.trim().isNotEmpty == true
          ? (chosen['name'] as String).trim()
          : 'guacaibao-v$versionName.apk',
      downloadUrl: (chosen['browser_download_url'] as String).trim(),
      apkSizeBytes: (chosen['size'] as num?)?.toInt() ?? 0,
      apkMd5: apkMd5,
      publishedAt: json['published_at'] as String?,
    );
  }

  static String? _extractMd5(String body) {
    if (body.isEmpty) return null;
    final match = RegExp(
      r'md5\s*[:：=]\s*([a-fA-F0-9]{32})',
      caseSensitive: false,
    ).firstMatch(body);
    return match?.group(1)?.toLowerCase();
  }

  static String _cleanReleaseNotes(String body) {
    if (body.isEmpty) return '';
    // 去掉单纯的 MD5 校验行，避免干扰长辈阅读
    final lines = body
        .split('\n')
        .where(
          (line) => !RegExp(
            r'^\s*md5\s*[:：=]\s*[a-fA-F0-9]{32}\s*$',
            caseSensitive: false,
          ).hasMatch(line),
        )
        .map((line) => line.trimRight())
        .toList();
    return lines.join('\n').trim();
  }
}

enum UpdateCheckStatus {
  hasUpdate,
  upToDate,
  ignored,
  throttled,
  unsupportedPlatform,
  error,
}

class UpdateCheckResult {
  final UpdateCheckStatus status;
  final String currentVersion;
  final AppReleaseInfo? release;
  final String? errorMessage;

  const UpdateCheckResult({
    required this.status,
    required this.currentVersion,
    this.release,
    this.errorMessage,
  });

  bool get hasUpdate =>
      status == UpdateCheckStatus.hasUpdate && release != null;
}

enum UpdateDownloadStatus {
  idle,
  starting,
  downloading,
  done,
  cancelled,
  error,
}

class UpdateDownloadState {
  final UpdateDownloadStatus status;
  final AppReleaseInfo? release;
  final int progress;
  final int max;
  final String? apkPath;
  final String? errorMessage;
  final int mirrorIndex;
  final bool isBackground;

  const UpdateDownloadState({
    this.status = UpdateDownloadStatus.idle,
    this.release,
    this.progress = 0,
    this.max = 0,
    this.apkPath,
    this.errorMessage,
    this.mirrorIndex = 0,
    this.isBackground = false,
  });

  bool get isActive =>
      status == UpdateDownloadStatus.starting ||
      status == UpdateDownloadStatus.downloading;

  double get fraction {
    if (max <= 0) return 0;
    final value = progress / max;
    if (value < 0) return 0;
    if (value > 1) return 1;
    return value;
  }

  int get percent => (fraction * 100).round();

  String get progressText {
    if (max <= 0) return '正在连接下载服务器...';
    final currentMb = (progress / (1024 * 1024)).toStringAsFixed(1);
    final totalMb = (max / (1024 * 1024)).toStringAsFixed(1);
    return '$currentMb MB / $totalMb MB';
  }

  UpdateDownloadState copyWith({
    UpdateDownloadStatus? status,
    AppReleaseInfo? release,
    int? progress,
    int? max,
    String? apkPath,
    String? errorMessage,
    int? mirrorIndex,
    bool? isBackground,
    bool clearError = false,
  }) {
    return UpdateDownloadState(
      status: status ?? this.status,
      release: release ?? this.release,
      progress: progress ?? this.progress,
      max: max ?? this.max,
      apkPath: apkPath ?? this.apkPath,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
      mirrorIndex: mirrorIndex ?? this.mirrorIndex,
      isBackground: isBackground ?? this.isBackground,
    );
  }
}

class UpdateNotFoundException implements Exception {
  const UpdateNotFoundException();
}

/// 应用内升级服务（检测 GitHub Releases + flutter_app_update 原生前后台下载与安装）
class UpdateService {
  static const String repoOwner = 'bkxwz';
  static const String repoName = 'maicai';
  static const String fallbackVersionName = '2.3.2';

  static const String latestReleaseApiUrl =
      'https://api.github.com/repos/$repoOwner/$repoName/releases/latest';

  static const String latestReleaseManifestUrl =
      'https://github.com/$repoOwner/$repoName/releases/latest/download/version.json';

  /// APK 下载线路：优先国内实测可用加速代理，失败可一键切换或回退 GitHub 直连
  static const List<String> downloadMirrorPrefixes = [
    'https://gh-proxy.com/',
    'https://ghfast.top/',
    'https://cdn.gh-proxy.com/',
    '',
  ];

  static const String _ignoredVersionKey = 'update_ignored_version';
  static const String _lastCheckMsKey = 'update_last_check_ms';
  static const Duration autoCheckCooldown = Duration(hours: 12);

  static final ValueNotifier<UpdateDownloadState> downloadState =
      ValueNotifier<UpdateDownloadState>(const UpdateDownloadState());

  static bool _listenerInitialized = false;
  static String? _cachedVersionName;

  /// 标准化版本号：去掉前导 `v`/`V` 以及 `+buildNumber`、`-prerelease` 后缀
  static String normalizeVersion(String raw) {
    var v = raw.trim();
    if (v.startsWith('v') || v.startsWith('V')) {
      v = v.substring(1);
    }
    final plusIdx = v.indexOf('+');
    if (plusIdx != -1) {
      v = v.substring(0, plusIdx);
    }
    final dashIdx = v.indexOf('-');
    if (dashIdx != -1) {
      v = v.substring(0, dashIdx);
    }
    return v.trim();
  }

  /// 语义化版本比较：`remote > local` 返回 `> 0`，相等返回 `0`，小于返回 `< 0`
  static int compareVersions(String remote, String local) {
    final rParts = normalizeVersion(remote)
        .split('.')
        .map((e) => int.tryParse(e) ?? 0)
        .toList();
    final lParts = normalizeVersion(local)
        .split('.')
        .map((e) => int.tryParse(e) ?? 0)
        .toList();

    final maxLen =
        rParts.length > lParts.length ? rParts.length : lParts.length;
    for (var i = 0; i < maxLen; i++) {
      final rv = i < rParts.length ? rParts[i] : 0;
      final lv = i < lParts.length ? lParts[i] : 0;
      if (rv != lv) return rv.compareTo(lv);
    }
    return 0;
  }

  static String buildDownloadUrl(String originalUrl, int mirrorIndex) {
    final safeIndex = mirrorIndex % downloadMirrorPrefixes.length;
    final prefix = downloadMirrorPrefixes[safeIndex];
    if (prefix.isEmpty) return originalUrl;
    return '$prefix$originalUrl';
  }

  static String mirrorLabel(int mirrorIndex) {
    final safeIndex = mirrorIndex % downloadMirrorPrefixes.length;
    if (downloadMirrorPrefixes[safeIndex].isEmpty) {
      return 'GitHub 直连';
    }
    return '加速线路 ${safeIndex + 1}';
  }

  /// 获取当前 App 版本号（如 `2.2.0`）
  static Future<String> getCurrentVersionName() async {
    if (_cachedVersionName != null) return _cachedVersionName!;
    if (!kIsWeb && Platform.isAndroid) {
      try {
        final name = await AzhonAppUpdate.getVersionName;
        if (name.trim().isNotEmpty) {
          _cachedVersionName = normalizeVersion(name);
          return _cachedVersionName!;
        }
      } catch (_) {
        // 单元测试或非原生环境回退
      }
    }
    _cachedVersionName = fallbackVersionName;
    return _cachedVersionName!;
  }

  /// 注册原生下载进度监听（幂等，只需调用一次）
  static void initListener() {
    if (_listenerInitialized || kIsWeb || !Platform.isAndroid) return;
    _listenerInitialized = true;
    AzhonAppUpdate.listener(_handleNativeResult);
  }

  static void _handleNativeResult(ResultModel model) {
    final current = downloadState.value;
    switch (model.type) {
      case ResultType.start:
        downloadState.value = current.copyWith(
          status: UpdateDownloadStatus.starting,
          progress: 0,
          clearError: true,
        );
        break;
      case ResultType.downloading:
        downloadState.value = current.copyWith(
          status: UpdateDownloadStatus.downloading,
          progress: model.progress ?? current.progress,
          max: model.max ?? current.max,
          clearError: true,
        );
        break;
      case ResultType.done:
        downloadState.value = current.copyWith(
          status: UpdateDownloadStatus.done,
          progress: current.max > 0 ? current.max : (model.max ?? 100),
          max: current.max > 0 ? current.max : (model.max ?? 100),
          apkPath: model.apk,
          isBackground: false,
          clearError: true,
        );
        break;
      case ResultType.cancel:
        downloadState.value = current.copyWith(
          status: UpdateDownloadStatus.cancelled,
          isBackground: false,
          clearError: true,
        );
        break;
      case ResultType.error:
        downloadState.value = current.copyWith(
          status: UpdateDownloadStatus.error,
          errorMessage: _friendlyErrorMessage(model.exception),
        );
        break;
      case null:
        break;
    }
  }

  static String _friendlyErrorMessage(String? raw) {
    if (raw == null || raw.trim().isEmpty) {
      return '下载失败，请换一条线路重试';
    }
    final lower = raw.toLowerCase();
    if (lower.contains('timeout') || lower.contains('timed out')) {
      return '网络连接超时，建议换线路重试';
    }
    if (lower.contains('unknownhost') || lower.contains('connect')) {
      return '无法连接下载服务器，请检查网络或换线路重试';
    }
    return '下载出错，请换一条线路重试';
  }

  /// 检查 GitHub 是否有新版 APK
  static Future<UpdateCheckResult> checkForUpdate({
    bool manual = false,
    HttpGetFn? httpGet,
    String? currentVersionOverride,
    DateTime? nowOverride,
    bool? isAndroidOverride,
  }) async {
    final currentVersion =
        currentVersionOverride ?? await getCurrentVersionName();
    final isAndroid = isAndroidOverride ?? (!kIsWeb && Platform.isAndroid);
    if (!isAndroid) {
      return UpdateCheckResult(
        status: UpdateCheckStatus.unsupportedPlatform,
        currentVersion: currentVersion,
      );
    }

    final prefs = await SharedPreferences.getInstance();
    final now = nowOverride ?? DateTime.now();

    // 自动静默检测增加冷却时间，避免每次冷启动频繁打 GitHub API
    if (!manual) {
      final lastCheckMs = prefs.getInt(_lastCheckMsKey) ?? 0;
      if (lastCheckMs > 0) {
        final elapsed = now.millisecondsSinceEpoch - lastCheckMs;
        if (elapsed >= 0 && elapsed < autoCheckCooldown.inMilliseconds) {
          return UpdateCheckResult(
            status: UpdateCheckStatus.throttled,
            currentVersion: currentVersion,
          );
        }
      }
    }

    final fetcher = httpGet ?? _defaultHttpGet;
    final fetchResult = await _fetchLatestReleaseBody(fetcher);
    if (fetchResult.notFound) {
      await prefs.setInt(_lastCheckMsKey, now.millisecondsSinceEpoch);
      return UpdateCheckResult(
        status: UpdateCheckStatus.upToDate,
        currentVersion: currentVersion,
      );
    }
    final body = fetchResult.body;
    if (body == null) {
      return UpdateCheckResult(
        status: UpdateCheckStatus.error,
        currentVersion: currentVersion,
        errorMessage: '暂时连不上更新服务器，请稍后再试',
      );
    }

    await prefs.setInt(_lastCheckMsKey, now.millisecondsSinceEpoch);

    try {
      final decoded = jsonDecode(body);
      if (decoded is! Map<String, dynamic>) {
        return UpdateCheckResult(
          status: UpdateCheckStatus.error,
          currentVersion: currentVersion,
          errorMessage: '更新信息格式异常',
        );
      }

      final release = AppReleaseInfo.fromGitHubReleaseJson(decoded);
      if (release == null) {
        return UpdateCheckResult(
          status: UpdateCheckStatus.upToDate,
          currentVersion: currentVersion,
        );
      }

      if (compareVersions(release.versionName, currentVersion) <= 0) {
        return UpdateCheckResult(
          status: UpdateCheckStatus.upToDate,
          currentVersion: currentVersion,
          release: release,
        );
      }

      if (!manual) {
        final ignoredVersion = prefs.getString(_ignoredVersionKey);
        if (ignoredVersion == release.versionName) {
          return UpdateCheckResult(
            status: UpdateCheckStatus.ignored,
            currentVersion: currentVersion,
            release: release,
          );
        }
      }

      return UpdateCheckResult(
        status: UpdateCheckStatus.hasUpdate,
        currentVersion: currentVersion,
        release: release,
      );
    } catch (_) {
      return UpdateCheckResult(
        status: UpdateCheckStatus.error,
        currentVersion: currentVersion,
        errorMessage: '解析版本信息失败，请稍后再试',
      );
    }
  }

  static Future<({String? body, bool notFound})> _fetchLatestReleaseBody(
    HttpGetFn fetcher,
  ) async {
    // 优先通过国内高速代理拉取 Release 里的 version.json，失败再回退 GitHub 官方 API
    final endpoints = <Uri>[
      Uri.parse('https://gh-proxy.com/$latestReleaseManifestUrl'),
      Uri.parse('https://ghfast.top/$latestReleaseManifestUrl'),
      Uri.parse(latestReleaseApiUrl),
    ];
    var sawNotFound = false;
    for (final uri in endpoints) {
      try {
        final text = await fetcher(uri, const Duration(seconds: 8));
        if (text.trim().isNotEmpty) {
          return (body: text, notFound: false);
        }
      } on UpdateNotFoundException {
        sawNotFound = true;
      } catch (_) {
        // 尝试下一个数据源
      }
    }
    if (sawNotFound) {
      return (body: null, notFound: true);
    }
    return (body: null, notFound: false);
  }

  static Future<String> _defaultHttpGet(Uri uri, Duration timeout) async {
    final client = HttpClient()..connectionTimeout = timeout;
    try {
      final request = await client.getUrl(uri).timeout(timeout);
      request.headers.set(
        HttpHeaders.acceptHeader,
        'application/vnd.github+json',
      );
      request.headers.set(
        HttpHeaders.userAgentHeader,
        'GuaCaiBao-App',
      );
      final response = await request.close().timeout(timeout);
      if (response.statusCode == HttpStatus.notFound) {
        throw const UpdateNotFoundException();
      }
      if (response.statusCode != HttpStatus.ok) {
        throw HttpException('HTTP ${response.statusCode}', uri: uri);
      }
      return await response.transform(utf8.decoder).join().timeout(timeout);
    } finally {
      client.close(force: true);
    }
  }

  /// 记录用户忽略某个版本（仅对自动检测生效）
  static Future<void> ignoreVersion(String versionName) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_ignoredVersionKey, normalizeVersion(versionName));
  }

  /// 开始下载并安装 APK（自动在通知栏展示进度，支持后台下载）
  static Future<bool> startDownload(
    AppReleaseInfo release, {
    int mirrorIndex = 0,
  }) async {
    initListener();
    final safeIndex = mirrorIndex % downloadMirrorPrefixes.length;
    final url = buildDownloadUrl(release.downloadUrl, safeIndex);

    downloadState.value = UpdateDownloadState(
      status: UpdateDownloadStatus.starting,
      release: release,
      progress: 0,
      max: release.apkSizeBytes,
      mirrorIndex: safeIndex,
      isBackground: false,
    );

    final model = UpdateModel(
      url,
      release.apkName,
      'ic_launcher',
      '',
      apkMD5: release.apkMd5,
      showNotification: true,
      jumpInstallPage: true,
      showBgdToast: false,
    );

    try {
      return await AzhonAppUpdate.update(model);
    } catch (e) {
      downloadState.value = downloadState.value.copyWith(
        status: UpdateDownloadStatus.error,
        errorMessage: _friendlyErrorMessage(e.toString()),
      );
      return false;
    }
  }

  /// 切换到下一条下载线路并重试
  static Future<bool> retryWithNextMirror() async {
    final current = downloadState.value;
    final release = current.release;
    if (release == null) return false;
    final nextIndex =
        (current.mirrorIndex + 1) % downloadMirrorPrefixes.length;
    return startDownload(release, mirrorIndex: nextIndex);
  }

  /// 切到后台继续下载（通知栏持续显示进度，下载完成后自动调起安装）
  static void moveToBackground() {
    if (!downloadState.value.isActive) return;
    downloadState.value = downloadState.value.copyWith(isBackground: true);
  }

  /// 重新打开进度弹窗（退出后台标记）
  static void bringToForeground() {
    if (!downloadState.value.isBackground) return;
    downloadState.value = downloadState.value.copyWith(isBackground: false);
  }

  /// 取消当前下载
  static Future<void> cancelDownload() async {
    try {
      await AzhonAppUpdate.cancel();
    } catch (_) {
      // 忽略取消时的非关键异常
    }
    downloadState.value = const UpdateDownloadState(
      status: UpdateDownloadStatus.cancelled,
    );
  }

  /// 若已下载完成但用户取消了系统安装界面，支持再次调起安装
  static Future<bool> installDownloadedApk() async {
    final path = downloadState.value.apkPath;
    if (path == null || path.isEmpty) return false;
    try {
      return await AzhonAppUpdate.install(path);
    } catch (_) {
      return false;
    }
  }

  /// 仅供单元测试重置静态状态
  @visibleForTesting
  static void resetForTest() {
    _cachedVersionName = null;
    downloadState.value = const UpdateDownloadState();
  }
}
