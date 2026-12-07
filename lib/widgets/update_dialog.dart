import 'package:flutter/material.dart';
import '../services/update_service.dart';

/// 面向长辈的大字版应用内升级弹窗，支持实时下载进度、后台下载与多线路重试
class UpdateDialog extends StatelessWidget {
  final AppReleaseInfo release;
  final String currentVersion;
  final bool allowIgnore;
  final VoidCallback? onMovedToBackground;

  const UpdateDialog({
    super.key,
    required this.release,
    required this.currentVersion,
    this.allowIgnore = false,
    this.onMovedToBackground,
  });

  static Future<void> show(
    BuildContext context, {
    required AppReleaseInfo release,
    required String currentVersion,
    bool allowIgnore = false,
    VoidCallback? onMovedToBackground,
  }) {
    UpdateService.bringToForeground();
    return showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => UpdateDialog(
        release: release,
        currentVersion: currentVersion,
        allowIgnore: allowIgnore,
        onMovedToBackground: onMovedToBackground,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<UpdateDownloadState>(
      valueListenable: UpdateService.downloadState,
      builder: (context, state, _) {
        final isSameRelease = state.release == null ||
            state.release!.versionName == release.versionName;
        final activeState =
            isSameRelease ? state : const UpdateDownloadState();

        return PopScope(
          canPop: !activeState.isActive,
          onPopInvokedWithResult: (didPop, _) {
            if (!didPop && activeState.isActive) {
              _handleMoveToBackground(context);
            }
          },
          child: Dialog(
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(20),
            ),
            insetPadding: const EdgeInsets.symmetric(horizontal: 20),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 20, 20, 16),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _buildHeader(),
                  const SizedBox(height: 14),
                  _buildReleaseNotesBox(),
                  const SizedBox(height: 16),
                  _buildStatusAndActions(context, activeState),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildHeader() {
    return Row(
      children: [
        Container(
          width: 46,
          height: 46,
          decoration: BoxDecoration(
            color: Colors.green.shade50,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: Colors.green.shade200),
          ),
          child: Icon(
            Icons.system_update_rounded,
            color: Colors.green.shade700,
            size: 28,
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '发现新版本 v${release.versionName}',
                style: const TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.bold,
                  color: Colors.black87,
                ),
              ),
              const SizedBox(height: 3),
              Text(
                '当前 v$currentVersion  ·  安装包 ${release.formattedSize}',
                style: TextStyle(
                  fontSize: 13,
                  color: Colors.grey.shade700,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildReleaseNotesBox() {
    return Container(
      constraints: const BoxConstraints(maxHeight: 160),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.grey.shade100,
        borderRadius: BorderRadius.circular(12),
      ),
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '更新内容：',
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.bold,
                color: Colors.grey.shade800,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              release.releaseNotes,
              style: const TextStyle(
                fontSize: 15,
                height: 1.5,
                color: Colors.black87,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildStatusAndActions(
    BuildContext context,
    UpdateDownloadState state,
  ) {
    switch (state.status) {
      case UpdateDownloadStatus.starting:
      case UpdateDownloadStatus.downloading:
        return _buildDownloadingSection(context, state);
      case UpdateDownloadStatus.done:
        return _buildDoneSection(context);
      case UpdateDownloadStatus.error:
        return _buildErrorSection(context, state);
      case UpdateDownloadStatus.idle:
      case UpdateDownloadStatus.cancelled:
        return _buildIdleActions(context);
    }
  }

  Widget _buildIdleActions(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(
          height: 50,
          child: FilledButton.icon(
            onPressed: () => UpdateService.startDownload(release),
            style: FilledButton.styleFrom(
              backgroundColor: Colors.green.shade700,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            icon: const Icon(Icons.download_rounded, size: 22),
            label: const Text(
              '立即升级',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
            ),
          ),
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            if (allowIgnore)
              Expanded(
                child: TextButton(
                  onPressed: () async {
                    await UpdateService.ignoreVersion(release.versionName);
                    if (context.mounted) Navigator.pop(context);
                  },
                  child: Text(
                    '跳过此版本',
                    style: TextStyle(
                      fontSize: 15,
                      color: Colors.grey.shade600,
                    ),
                  ),
                ),
              ),
            Expanded(
              child: TextButton(
                onPressed: () => Navigator.pop(context),
                child: Text(
                  '以后再说',
                  style: TextStyle(
                    fontSize: 15,
                    color: Colors.grey.shade700,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildDownloadingSection(
    BuildContext context,
    UpdateDownloadState state,
  ) {
    final isIndeterminate =
        state.status == UpdateDownloadStatus.starting || state.max <= 0;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              isIndeterminate ? '正在准备下载...' : '正在下载  ${state.percent}%',
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.bold,
                color: Colors.green.shade800,
              ),
            ),
            Text(
              UpdateService.mirrorLabel(state.mirrorIndex),
              style: TextStyle(
                fontSize: 13,
                color: Colors.grey.shade600,
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        ClipRRect(
          borderRadius: BorderRadius.circular(8),
          child: LinearProgressIndicator(
            value: isIndeterminate ? null : state.fraction,
            minHeight: 12,
            backgroundColor: Colors.green.shade100,
            color: Colors.green.shade700,
          ),
        ),
        const SizedBox(height: 6),
        Text(
          state.progressText,
          textAlign: TextAlign.right,
          style: TextStyle(fontSize: 13, color: Colors.grey.shade700),
        ),
        const SizedBox(height: 14),
        Row(
          children: [
            Expanded(
              child: OutlinedButton(
                onPressed: () async {
                  await UpdateService.cancelDownload();
                  if (context.mounted) Navigator.pop(context);
                },
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size(0, 46),
                  side: BorderSide(color: Colors.grey.shade400),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                child: Text(
                  '取消下载',
                  style: TextStyle(
                    fontSize: 15,
                    color: Colors.grey.shade800,
                  ),
                ),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              flex: 2,
              child: FilledButton.icon(
                onPressed: () => _handleMoveToBackground(context),
                style: FilledButton.styleFrom(
                  minimumSize: const Size(0, 46),
                  backgroundColor: Colors.green.shade700,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                icon: const Icon(Icons.visibility_off_outlined, size: 18),
                label: const Text(
                  '后台下载',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildDoneSection(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(
            color: Colors.green.shade50,
            borderRadius: BorderRadius.circular(10),
          ),
          child: Row(
            children: [
              Icon(Icons.check_circle_rounded, color: Colors.green.shade700),
              const SizedBox(width: 8),
              const Expanded(
                child: Text(
                  '新版本已下载完成，如未自动弹出安装界面请点下方按钮',
                  style: TextStyle(fontSize: 14, color: Colors.black87),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        SizedBox(
          height: 48,
          child: FilledButton.icon(
            onPressed: () => UpdateService.installDownloadedApk(),
            style: FilledButton.styleFrom(
              backgroundColor: Colors.green.shade700,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            icon: const Icon(Icons.install_mobile_rounded),
            label: const Text(
              '立即安装',
              style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
            ),
          ),
        ),
        const SizedBox(height: 6),
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(
            '关闭',
            style: TextStyle(fontSize: 15, color: Colors.grey.shade700),
          ),
        ),
      ],
    );
  }

  Widget _buildErrorSection(
    BuildContext context,
    UpdateDownloadState state,
  ) {
    final nextIndex =
        (state.mirrorIndex + 1) % UpdateService.downloadMirrorPrefixes.length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(
            color: Colors.red.shade50,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: Colors.red.shade200),
          ),
          child: Row(
            children: [
              Icon(Icons.error_outline_rounded, color: Colors.red.shade700),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  state.errorMessage ?? '下载失败，请换线路重试',
                  style: TextStyle(fontSize: 14, color: Colors.red.shade900),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        SizedBox(
          height: 48,
          child: FilledButton.icon(
            onPressed: () => UpdateService.retryWithNextMirror(),
            style: FilledButton.styleFrom(
              backgroundColor: Colors.orange.shade700,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            icon: const Icon(Icons.refresh_rounded),
            label: Text(
              '换线路重试（${UpdateService.mirrorLabel(nextIndex)}）',
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
            ),
          ),
        ),
        const SizedBox(height: 6),
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(
            '稍后再说',
            style: TextStyle(fontSize: 15, color: Colors.grey.shade700),
          ),
        ),
      ],
    );
  }

  void _handleMoveToBackground(BuildContext context) {
    UpdateService.moveToBackground();
    Navigator.pop(context);
    onMovedToBackground?.call();
  }
}
