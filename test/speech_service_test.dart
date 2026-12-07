import 'dart:typed_data';
import 'package:flutter_test/flutter_test.dart';
import 'package:li_cal/services/speech_service.dart';

void main() {
  group('SpeechService WAV builder', () {
    test('builds a valid RIFF/WAVE PCM header with concatenated chunks', () {
      final c1 = Uint8List.fromList([1, 2, 3, 4]);
      final c2 = Uint8List.fromList([5, 6, 7, 8]);
      final wav = SpeechService.buildCombinedWav([c1, c2]);

      expect(String.fromCharCodes(wav.sublist(0, 4)), 'RIFF');
      expect(String.fromCharCodes(wav.sublist(8, 12)), 'WAVE');
      expect(String.fromCharCodes(wav.sublist(12, 16)), 'fmt ');
      expect(String.fromCharCodes(wav.sublist(36, 40)), 'data');

      final view = ByteData.sublistView(wav);
      final riffSize = view.getUint32(4, Endian.little);
      final dataSize = view.getUint32(40, Endian.little);
      expect(riffSize, wav.length - 8);
      expect(dataSize, wav.length - 44);
      // 4 bytes c1 + 480 bytes 15ms gap + 4 bytes c2 = 488 bytes
      expect(dataSize, 488);
    });
  });
}
