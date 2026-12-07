import 'package:flutter_tts/flutter_tts.dart';
import '../utils/format.dart';

/// 语音播报服务（确认记账后播报中文金额）
class SpeechService {
  static final FlutterTts _tts = FlutterTts();
  static bool _initialized = false;

  static Future<void> _ensureInitialized() async {
    if (_initialized) return;
    _initialized = true;
    try {
      await _tts.setLanguage('zh-CN');
      await _tts.setSpeechRate(0.5);
      await _tts.setVolume(1.0);
      await _tts.setPitch(1.0);
    } catch (_) {
      // 设备无 TTS 引擎时静默降级，不影响记账
    }
  }

  /// 播报金额，如 18 -> "十八元"、26 -> "二十六元"
  static Future<void> speakAmount(double amount) async {
    try {
      await _ensureInitialized();
      final text = amountToChineseSpeech(amount);
      await _tts.stop();
      await _tts.speak(text);
    } catch (_) {
      // 忽略不支持 TTS 的环境异常
    }
  }
}
