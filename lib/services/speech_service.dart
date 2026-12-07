import 'package:flutter_tts/flutter_tts.dart';
import '../utils/format.dart';

/// 语音播报服务（确认记账后播报中文金额）
class SpeechService {
  static FlutterTts? _tts;
  static bool _initialized = false;

  /// 在应用启动时预热 TTS 引擎，避免首次记账时引擎尚未绑定
  static Future<void> init() async {
    if (_initialized) return;
    _initialized = true;
    try {
      final tts = FlutterTts();
      _tts = tts;
      final langResult = await tts.setLanguage('zh-CN');
      if (langResult == 0) {
        await tts.setLanguage('zh');
      }
      await tts.setSpeechRate(0.5);
      await tts.setVolume(1.0);
      await tts.setPitch(1.0);
    } catch (_) {
      // 设备无可用 TTS 引擎时静默降级，不影响记账
    }
  }

  /// 播报金额，如 18 -> "十八元"、26 -> "二十六元"
  static Future<void> speakAmount(double amount) async {
    try {
      if (!_initialized || _tts == null) {
        await init();
      }
      final tts = _tts;
      if (tts == null) return;

      final text = amountToChineseSpeech(amount);
      final result = await tts.speak(text);
      // 若系统 TTS 引擎正在异步绑定，短暂等待后重试一次
      if (result != 1) {
        await Future.delayed(const Duration(milliseconds: 350));
        await tts.speak(text);
      }
    } catch (_) {
      // 忽略不支持 TTS 的环境异常
    }
  }
}
