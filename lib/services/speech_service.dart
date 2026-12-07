import 'dart:typed_data';
import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/services.dart';
import '../utils/format.dart';

/// 纯离线粤语金额播报服务（内置 16 个粤语 WAV 音频片段，内存无缝拼接，100% 不依赖系统 TTS）
class SpeechService {
  static const int _sampleRate = 16000;
  static const int _channels = 1;
  static const int _bitsPerSample = 16;

  static const List<String> _allTokens = [
    '0',
    '1',
    '2',
    '3',
    '4',
    '5',
    '6',
    '7',
    '8',
    '9',
    '10',
    '100',
    '1000',
    '10000',
    'dot',
    'yuan',
  ];

  static final Map<String, Uint8List> _pcmCache = {};
  static AudioPlayer? _player;
  static bool _initialized = false;

  /// 预加载 16 个离线粤语音频到内存，保证记账瞬间零延迟播报
  static Future<void> init() async {
    if (_initialized) return;
    _initialized = true;
    try {
      _player ??= AudioPlayer();
      await _player!.setReleaseMode(ReleaseMode.stop);
      await Future.wait(_allTokens.map(_loadTokenPcm));
    } catch (_) {
      // 静默降级，不影响记账主流程
    }
  }

  static Future<void> _loadTokenPcm(String token) async {
    if (_pcmCache.containsKey(token)) return;
    try {
      final data = await rootBundle.load('assets/audio/yue/$token.wav');
      final bytes = data.buffer.asUint8List(
        data.offsetInBytes,
        data.lengthInBytes,
      );
      final pcm = _extractWavPcm(bytes);
      if (pcm.isNotEmpty) {
        _pcmCache[token] = pcm;
      }
    } catch (_) {
      // 忽略单个资源异常
    }
  }

  /// 解析标准 RIFF/WAVE 的 data 块（兼容带额外 metadata chunk 的 WAV）
  static Uint8List _extractWavPcm(Uint8List wav) {
    if (wav.length < 44) return Uint8List(0);
    var offset = 12; // 跳过 'RIFF' + size + 'WAVE'
    final view = ByteData.sublistView(wav);
    while (offset + 8 <= wav.length) {
      final id = String.fromCharCodes(wav.sublist(offset, offset + 4));
      final chunkSize = view.getUint32(offset + 4, Endian.little);
      final dataStart = offset + 8;
      if (id == 'data') {
        final end = (dataStart + chunkSize).clamp(dataStart, wav.length);
        return wav.sublist(dataStart, end);
      }
      offset = dataStart + chunkSize + (chunkSize.isOdd ? 1 : 0);
    }
    return wav.sublist(44);
  }

  /// 将多个 16kHz 16-bit 单声道 PCM 片段无缝拼接为单个 WAV 字节流
  static Uint8List buildCombinedWav(List<Uint8List> chunks) {
    // 音节之间保留 15ms 极短间隔，读起来自然清晰不粘连
    const gapBytes = (_sampleRate * 2 * 15) ~/ 1000;
    var pcmLength = 0;
    for (var i = 0; i < chunks.length; i++) {
      pcmLength += chunks[i].length;
      if (i < chunks.length - 1) {
        pcmLength += gapBytes;
      }
    }

    final totalSize = 44 + pcmLength;
    final out = Uint8List(totalSize);
    final header = ByteData.sublistView(out, 0, 44);

    // RIFF header
    out.setRange(0, 4, 'RIFF'.codeUnits);
    header.setUint32(4, totalSize - 8, Endian.little);
    out.setRange(8, 12, 'WAVE'.codeUnits);

    // fmt chunk
    out.setRange(12, 16, 'fmt '.codeUnits);
    header.setUint32(16, 16, Endian.little); // PCM fmt chunk size
    header.setUint16(20, 1, Endian.little); // PCM format
    header.setUint16(22, _channels, Endian.little);
    header.setUint32(24, _sampleRate, Endian.little);
    header.setUint32(
      28,
      _sampleRate * _channels * (_bitsPerSample ~/ 8),
      Endian.little,
    );
    header.setUint16(32, _channels * (_bitsPerSample ~/ 8), Endian.little);
    header.setUint16(34, _bitsPerSample, Endian.little);

    // data chunk
    out.setRange(36, 40, 'data'.codeUnits);
    header.setUint32(40, pcmLength, Endian.little);

    var cursor = 44;
    for (var i = 0; i < chunks.length; i++) {
      out.setRange(cursor, cursor + chunks[i].length, chunks[i]);
      cursor += chunks[i].length;
      if (i < chunks.length - 1) {
        cursor += gapBytes; // Uint8List 默认填 0 即静音
      }
    }
    return out;
  }

  /// 离线粤语播报金额，如 18 -> "十八元"、26 -> "二十六元"
  static Future<void> speakAmount(double amount) async {
    try {
      if (!_initialized) {
        await init();
      }
      final tokens = amountToSpeechTokens(amount);
      if (tokens.isEmpty) return;

      final chunks = <Uint8List>[];
      for (final token in tokens) {
        if (!_pcmCache.containsKey(token)) {
          await _loadTokenPcm(token);
        }
        final pcm = _pcmCache[token];
        if (pcm != null && pcm.isNotEmpty) {
          chunks.add(pcm);
        }
      }
      if (chunks.isEmpty) return;

      final wavBytes = buildCombinedWav(chunks);
      final player = _player ??= AudioPlayer();
      await player.stop();
      await player.play(BytesSource(wavBytes, mimeType: 'audio/wav'));
    } catch (_) {
      // 忽略播放异常，不影响记账
    }
  }
}
