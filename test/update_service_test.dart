import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:li_cal/services/update_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    UpdateService.resetForTest();
  });

  group('Version normalization & comparison', () {
    test('normalizes v prefix, build number, and prerelease suffix', () {
      expect(UpdateService.normalizeVersion('v2.3.0'), '2.3.0');
      expect(UpdateService.normalizeVersion('V2.3.1+20301'), '2.3.1');
      expect(UpdateService.normalizeVersion('2.4.0-beta.1'), '2.4.0');
      expect(UpdateService.normalizeVersion(' 2.2.0 '), '2.2.0');
    });

    test('compares semantic versions accurately', () {
      expect(UpdateService.compareVersions('v2.3.0', '2.2.0'), greaterThan(0));
      expect(UpdateService.compareVersions('2.2.10', '2.2.2'), greaterThan(0));
      expect(UpdateService.compareVersions('2.3', '2.2.9'), greaterThan(0));
      expect(UpdateService.compareVersions('v2.2.0', '2.2.0+20200'), 0);
      expect(UpdateService.compareVersions('2.1.9', '2.2.0'), lessThan(0));
    });
  });

  group('AppReleaseInfo parsing', () {
    test('parses release apk, cleans md5 line, and formats size', () {
      final json = <String, dynamic>{
        'tag_name': 'v2.3.0',
        'body': '1. 新增应用内升级\n2. 优化大字显示\nMD5: 0123456789ABCDEF0123456789abcdef',
        'published_at': '2026-12-07T09:00:00Z',
        'assets': [
          {
            'name': 'app-debug.apk',
            'size': 1024 * 1024 * 30,
            'browser_download_url':
                'https://github.com/bkxwz/maicai/releases/download/v2.3.0/app-debug.apk',
          },
          {
            'name': 'app-release.apk',
            'size': (21.5 * 1024 * 1024).round(),
            'browser_download_url':
                'https://github.com/bkxwz/maicai/releases/download/v2.3.0/app-release.apk',
          },
        ],
      };

      final info = AppReleaseInfo.fromGitHubReleaseJson(json);
      expect(info, isNotNull);
      expect(info!.versionName, '2.3.0');
      expect(info.apkName, 'app-release.apk');
      expect(info.apkMd5, '0123456789abcdef0123456789abcdef');
      expect(info.releaseNotes, '1. 新增应用内升级\n2. 优化大字显示');
      expect(info.formattedSize, '21.5 MB');
    });

    test('returns null when release contains no apk asset', () {
      final json = <String, dynamic>{
        'tag_name': 'v2.3.0',
        'body': 'notes',
        'assets': [
          {
            'name': 'source.zip',
            'size': 1024,
            'browser_download_url': 'https://example.com/source.zip',
          },
        ],
      };

      expect(AppReleaseInfo.fromGitHubReleaseJson(json), isNull);
    });
  });

  group('Mirror download URL builder', () {
    test('builds proxy URLs and falls back to direct GitHub URL', () {
      const origin =
          'https://github.com/bkxwz/maicai/releases/download/v2.3.0/app-release.apk';
      expect(
        UpdateService.buildDownloadUrl(origin, 0),
        'https://gh-proxy.com/$origin',
      );
      expect(
        UpdateService.buildDownloadUrl(origin, 1),
        'https://ghfast.top/$origin',
      );
      expect(
        UpdateService.buildDownloadUrl(origin, 2),
        'https://cdn.gh-proxy.com/$origin',
      );
      expect(UpdateService.buildDownloadUrl(origin, 3), origin);
      expect(UpdateService.mirrorLabel(0), '加速线路 1');
      expect(UpdateService.mirrorLabel(3), 'GitHub 直连');
    });
  });

  group('UpdateService.checkForUpdate', () {
    String releaseJson(String tag) => jsonEncode({
          'tag_name': tag,
          'body': '新增语音播报优化',
          'assets': [
            {
              'name': 'guacaibao-$tag-release.apk',
              'size': 20 * 1024 * 1024,
              'browser_download_url':
                  'https://github.com/bkxwz/maicai/releases/download/$tag/guacaibao-$tag-release.apk',
            },
          ],
        });

    test('detects newer release and supports mirror API fallback', () async {
      var calls = 0;
      final result = await UpdateService.checkForUpdate(
        manual: true,
        currentVersionOverride: '2.2.0',
        isAndroidOverride: true,
        httpGet: (uri, _) async {
          calls++;
          if (calls == 1) {
            throw Exception('timeout');
          }
          return releaseJson('v2.3.0');
        },
      );

      expect(calls, 2);
      expect(result.status, UpdateCheckStatus.hasUpdate);
      expect(result.hasUpdate, isTrue);
      expect(result.release?.versionName, '2.3.0');
    });

    test('returns upToDate when remote version is not newer', () async {
      final result = await UpdateService.checkForUpdate(
        manual: true,
        currentVersionOverride: '2.2.0',
        isAndroidOverride: true,
        httpGet: (_, __) async => releaseJson('v2.2.0'),
      );

      expect(result.status, UpdateCheckStatus.upToDate);
      expect(result.hasUpdate, isFalse);
    });

    test('respects ignored version on auto check but not manual check',
        () async {
      await UpdateService.ignoreVersion('2.3.0');

      final autoRes = await UpdateService.checkForUpdate(
        manual: false,
        currentVersionOverride: '2.2.0',
        isAndroidOverride: true,
        httpGet: (_, __) async => releaseJson('v2.3.0'),
      );
      expect(autoRes.status, UpdateCheckStatus.ignored);

      final manualRes = await UpdateService.checkForUpdate(
        manual: true,
        currentVersionOverride: '2.2.0',
        isAndroidOverride: true,
        httpGet: (_, __) async => releaseJson('v2.3.0'),
      );
      expect(manualRes.status, UpdateCheckStatus.hasUpdate);
    });

    test('throttles repeated auto checks within cooldown window', () async {
      final t0 = DateTime(2026, 12, 7, 10, 0, 0);
      final first = await UpdateService.checkForUpdate(
        manual: false,
        currentVersionOverride: '2.2.0',
        isAndroidOverride: true,
        nowOverride: t0,
        httpGet: (_, __) async => releaseJson('v2.2.0'),
      );
      expect(first.status, UpdateCheckStatus.upToDate);

      final second = await UpdateService.checkForUpdate(
        manual: false,
        currentVersionOverride: '2.2.0',
        isAndroidOverride: true,
        nowOverride: t0.add(const Duration(hours: 2)),
        httpGet: (_, __) async => fail('should not call network in cooldown'),
      );
      expect(second.status, UpdateCheckStatus.throttled);
    });

    test('treats HTTP 404 (no release yet) as upToDate', () async {
      final result = await UpdateService.checkForUpdate(
        manual: true,
        currentVersionOverride: '2.3.0',
        isAndroidOverride: true,
        httpGet: (_, __) async => throw const UpdateNotFoundException(),
      );

      expect(result.status, UpdateCheckStatus.upToDate);
      expect(result.hasUpdate, isFalse);
    });

    test('returns error when all endpoints fail', () async {
      final result = await UpdateService.checkForUpdate(
        manual: true,
        currentVersionOverride: '2.2.0',
        isAndroidOverride: true,
        httpGet: (_, __) async => throw Exception('network down'),
      );

      expect(result.status, UpdateCheckStatus.error);
      expect(result.errorMessage, isNotNull);
    });
  });
}
