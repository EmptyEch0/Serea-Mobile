// Voice TTS offline playback service wrapper.
import 'package:flutter_tts/flutter_tts.dart';

class VoiceService {
  final FlutterTts _tts = FlutterTts();
  bool _isPlaying = false;

  VoiceService() {
    _initTts();
  }

  void _initTts() {
    _tts.setStartHandler(() {
      _isPlaying = true;
    });

    _tts.setCompletionHandler(() {
      _isPlaying = false;
    });

    _tts.setErrorHandler((msg) {
      _isPlaying = false;
    });
  }

  bool get isPlaying => _isPlaying;

  /// Speaks the given text offline.
  Future<void> speak(String text, {double rate = 0.5, String lang = 'en-US'}) async {
    await _tts.setLanguage(lang);
    await _tts.setSpeechRate(rate);
    await _tts.setVolume(1.0);
    await _tts.speak(text);
    _isPlaying = true;
  }

  /// Pauses speaking.
  Future<void> pause() async {
    await _tts.pause();
    _isPlaying = false;
  }

  /// Stops speaking completely.
  Future<void> stop() async {
    await _tts.stop();
    _isPlaying = false;
  }

  /// Gets list of available voices from device TTS engines.
  Future<List<String>> getVoices() async {
    try {
      final voices = await _tts.getVoices;
      return (voices as List).map((v) => v.toString()).toList();
    } catch (_) {
      return [];
    }
  }
}
