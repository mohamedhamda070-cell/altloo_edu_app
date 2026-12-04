import 'package:flutter_tts/flutter_tts.dart';
import 'package:speech_to_text/speech_to_text.dart' as stt;

import 'store.dart';

/// الوضع الصوتي: الطالب بيتكلم والمساعد بيرد بصوت عربي — كله على الموبايل ومجاني.
class Voice {
  static final FlutterTts _tts = FlutterTts();
  static final stt.SpeechToText _stt = stt.SpeechToText();
  static bool _ttsReady = false;
  static bool _sttReady = false;
  static String? _locale;

  static bool get listening => _stt.isListening;

  /// بيحضّر محرك الكلام العربي من النظام.
  static Future<void> initTts() async {
    if (_ttsReady) return;
    try {
      final langs = await _tts.getLanguages;
      String? ar;
      if (langs is List) {
        for (final l in langs) {
          final s = l.toString();
          if (s.toLowerCase().startsWith('ar')) {
            if (s.toLowerCase().contains('eg')) {
              ar = s;
              break;
            }
            ar ??= s;
          }
        }
      }
      await _tts.setLanguage(ar ?? 'ar-EG');
      await _tts.setSpeechRate(0.48);
      await _tts.setPitch(1.0);
      await _tts.setVolume(1.0);
      _ttsReady = true;
    } catch (_) {}
  }

  /// بينطق نص عربي (بعد تنضيف بسيط من الرموز).
  static Future<void> speak(String text) async {
    if (!Store.voiceOn) return;
    final clean = _clean(text);
    if (clean.isEmpty) return;
    await initTts();
    try {
      await _tts.stop();
      await _tts.speak(clean);
    } catch (_) {}
  }

  static Future<void> stop() async {
    try {
      await _tts.stop();
    } catch (_) {}
  }

  /// بيبدأ يسمع. بيرجّع false لو الجهاز مش بيدعم الكلام أو الميكروفون مش متاح.
  static Future<bool> startListening(void Function(String) onText) async {
    try {
      if (!_sttReady) {
        _sttReady = await _stt.initialize(
          onError: (_) {},
          onStatus: (_) {},
        );
      }
      if (!_sttReady) return false;
      await stop();
      final locales = await _stt.locales();
      String? ar;
      for (final l in locales) {
        final id = l.localeId.toLowerCase();
        if (id.startsWith('ar')) {
          if (id.contains('eg')) {
            ar = l.localeId;
            break;
          }
          ar ??= l.localeId;
        }
      }
      _locale = ar;
      await _stt.listen(
        localeId: _locale,
        listenMode: stt.ListenMode.dictation,
        partialResults: false,
        cancelOnError: true,
        onResult: (r) {
          final t = r.recognizedWords.trim();
          if (t.isNotEmpty && r.finalResult) onText(t);
        },
      );
      return true;
    } catch (_) {
      return false;
    }
  }

  static Future<void> stopListening() async {
    try {
      await _stt.stop();
    } catch (_) {}
  }

  static String _clean(String text) {
    var s = text;
    s = s.replaceAll(RegExp(r'[*_#`>]'), ' ');
    s = s.replaceAll(RegExp(r'https?://\S+'), ' ');
    s = s.replaceAll(RegExp(r'\s+'), ' ');
    if (s.length > 700) s = '${s.substring(0, 700)}…';
    return s.trim();
  }
}
