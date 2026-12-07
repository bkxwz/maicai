import 'dart:math' as math;
import 'dart:typed_data';
import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/services.dart';

class SoundService {
  static AudioPlayer? _clickPlayer;
  static Uint8List? _clickWav;
  static bool _initialized = false;

  /// 生成一个响亮清脆的 36ms 实体按键轻敲声（16kHz 16-bit 单声道 WAV）
  /// 不依赖系统“触摸音效”开关，任何安卓真机都能清晰出声
  static Uint8List _buildKeyClickWav() {
    const sampleRate = 16000;
    const durationMs = 36;
    const sampleCount = (sampleRate * durationMs) ~/ 1000;
    final pcmBytes = sampleCount * 2;
    final out = Uint8List(44 + pcmBytes);
    final header = ByteData.sublistView(out, 0, 44);

    out.setRange(0, 4, 'RIFF'.codeUnits);
    header.setUint32(4, 36 + pcmBytes, Endian.little);
    out.setRange(8, 12, 'WAVE'.codeUnits);
    out.setRange(12, 16, 'fmt '.codeUnits);
    header.setUint32(16, 16, Endian.little);
    header.setUint16(20, 1, Endian.little);
    header.setUint16(22, 1, Endian.little);
    header.setUint32(24, sampleRate, Endian.little);
    header.setUint32(28, sampleRate * 2, Endian.little);
    header.setUint16(32, 2, Endian.little);
    header.setUint16(34, 16, Endian.little);
    out.setRange(36, 40, 'data'.codeUnits);
    header.setUint32(40, pcmBytes, Endian.little);

    final samples = ByteData.sublistView(out, 44);
    for (var i = 0; i < sampleCount; i++) {
      final t = i / sampleRate;
      final progress = i / sampleCount;
      // 快速起音 + 饱满双谐波 + 柔和衰减，音量更响亮清脆
      final attack = progress < 0.06 ? progress / 0.06 : 1.0;
      final decay = math.exp(-progress * 4.5);
      final freq = 1200.0 - 520.0 * progress;
      final fundamental = math.sin(2 * math.pi * freq * t);
      final harmonic = 0.35 * math.sin(2 * math.pi * freq * 2.0 * t);
      final wave = ((fundamental + harmonic) / 1.35) * attack * decay;
      final value = (wave * 32000).round().clamp(-32767, 32767);
      samples.setInt16(i * 2, value, Endian.little);
    }
    return out;
  }

  /// 预热按键音效播放器（低延迟模式，独立于粤语播报播放器）
  static Future<void> init() async {
    if (_initialized) return;
    _initialized = true;
    try {
      _clickWav ??= _buildKeyClickWav();
      final player = AudioPlayer(playerId: 'sfx_keypad_click');
      await player.setPlayerMode(PlayerMode.lowLatency);
      await player.setReleaseMode(ReleaseMode.stop);
      await player.setVolume(1.0);
      _clickPlayer = player;
    } catch (_) {}
  }

  /// 按键音 - 独立低延迟按键音效 + 轻触震动
  static Future<void> playKeyClick() async {
    try {
      HapticFeedback.lightImpact();
      if (!_initialized) {
        await init();
      }
      final player = _clickPlayer;
      final wav = _clickWav;
      if (player != null && wav != null) {
        await player.stop();
        await player.play(BytesSource(wav, mimeType: 'audio/wav'));
      } else {
        await SystemSound.play(SystemSoundType.click);
      }
    } catch (_) {}
  }

  /// 确认音 - 中等触反馈
  static Future<void> playConfirm() async {
    try {
      HapticFeedback.mediumImpact();
    } catch (_) {}
  }

  /// 完成提示 - 重触反馈（金额由粤语离线语音播报）
  static Future<void> playSuccess() async {
    try {
      HapticFeedback.heavyImpact();
    } catch (_) {}
  }

  /// 删除反馈 - 轻微震动 + 轻触音效
  static Future<void> playDelete() async {
    try {
      await HapticFeedback.lightImpact();
      await SystemSound.play(SystemSoundType.click);
    } catch (_) {}
  }

  /// 错误提示音 - 强烈震动区分
  static Future<void> playError() async {
    try {
      HapticFeedback.heavyImpact();
      await Future.delayed(const Duration(milliseconds: 60));
      HapticFeedback.heavyImpact();
      await Future.delayed(const Duration(milliseconds: 60));
      HapticFeedback.heavyImpact();
    } catch (_) {}
  }
}
