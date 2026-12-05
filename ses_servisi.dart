// Türkçe metinden sese (TTS), konuşmadan metne (STT) ve titreşim geri bildirimi.
import 'dart:async';

import 'package:flutter_tts/flutter_tts.dart';
import 'package:speech_to_text/speech_recognition_error.dart';
import 'package:speech_to_text/speech_recognition_result.dart';
import 'package:speech_to_text/speech_to_text.dart';
import 'package:vibration/vibration.dart';

class SesServisi {
  final FlutterTts _tts = FlutterTts();
  final SpeechToText _stt = SpeechToText();
  bool sttHazir = false;
  bool dinliyor = false;
  bool konusuyor = false;
  String _yerel = 'tr_TR';
  double konusmaHizi = 0.5;

  // O anki dinleme oturumu
  Completer<String>? _bekleyen;
  String _sonKelimeler = '';
  String sonHata = '';

  void _bitir(String metin) {
    final b = _bekleyen;
    if (b != null && !b.isCompleted) b.complete(metin);
  }

  Future<void> baslat() async {
    await _tts.setLanguage('tr-TR');
    await _tts.setSpeechRate(konusmaHizi);
    await _tts.setPitch(1.0);
    await _tts.setVolume(1.0);
    await _tts.awaitSpeakCompletion(true);

    sttHazir = await _stt.initialize(
      onError: (SpeechRecognitionError e) {
        sonHata = e.errorMsg;
        dinliyor = false;
        // "error_no_match" gibi hatalarda o ana kadar duyulanı kullan
        _bitir(_sonKelimeler);
      },
      onStatus: (String s) {
        // ÖNEMLİ: 'notListening' konuşma bitince gelir ama son metin ondan SONRA gelir.
        // Bu yüzden yalnızca 'done' durumunda, biraz bekleyip o ana kadar duyulanla bitiriyoruz.
        if (s == 'done') {
          dinliyor = false;
          final c = _bekleyen;
          Future.delayed(const Duration(milliseconds: 1500), () {
            if (c != null && identical(c, _bekleyen) && !c.isCompleted) c.complete(_sonKelimeler);
          });
        }
      },
    );
    if (sttHazir) {
      final yereller = await _stt.locales();
      final tr = yereller.where((l) => l.localeId.toLowerCase().replaceAll('-', '_').startsWith('tr'));
      if (tr.isNotEmpty) _yerel = tr.first.localeId;
    }
  }

  Future<void> hiziAyarla(double h) async {
    konusmaHizi = h.clamp(0.2, 0.9);
    await _tts.setSpeechRate(konusmaHizi);
  }

  Future<void> konus(String metin) async {
    if (dinliyor) await dinlemeyiDurdur();
    await _tts.stop();
    konusuyor = true;
    try {
      await _tts.speak(metin);
    } finally {
      konusuyor = false;
    }
  }

  Future<void> sustur() async {
    konusuyor = false;
    await _tts.stop();
  }

  /// Mikrofonu açar, kullanıcı konuşmayı bitirince metni döndürür (boş = anlaşılmadı).
  Future<String> dinle() async {
    if (!sttHazir) return '';
    await _tts.stop();
    // TTS hoparlörü bırakmadan mikrofon açılırsa ilk kelimeler kaçabiliyor
    await Future.delayed(const Duration(milliseconds: 250));
    final tamam = Completer<String>();
    _bekleyen = tamam;
    _sonKelimeler = '';
    sonHata = '';
    dinliyor = true;
    await _stt.listen(
      localeId: _yerel,
      listenFor: const Duration(seconds: 12),
      pauseFor: const Duration(seconds: 3),
      listenOptions: SpeechListenOptions(
        partialResults: true, // ara sonuçları da sakla; son sonuç gelmezse onları kullan
        cancelOnError: true,
        listenMode: ListenMode.dictation,
      ),
      onResult: (SpeechRecognitionResult r) {
        if (r.recognizedWords.isNotEmpty) _sonKelimeler = r.recognizedWords;
        if (r.finalResult) _bitir(r.recognizedWords.isNotEmpty ? r.recognizedWords : _sonKelimeler);
      },
    );
    final sonuc = await tamam.future.timeout(const Duration(seconds: 16), onTimeout: () => _sonKelimeler);
    dinliyor = false;
    return sonuc;
  }

  Future<void> dinlemeyiDurdur() async {
    dinliyor = false;
    await _stt.stop();
  }

  /// Titreşim desenleri: sağ = 2 kısa, sol = 3 kısa, uyarı = 1 uzun, varış = uzun-kısa-uzun
  Future<void> titret(String? tip) async {
    if (tip == null) return;
    if (await Vibration.hasVibrator() != true) return;
    switch (tip) {
      case 'sag':
        await Vibration.vibrate(pattern: [0, 150, 120, 150]);
        break;
      case 'sol':
        await Vibration.vibrate(pattern: [0, 150, 120, 150, 120, 150]);
        break;
      case 'uyari':
        await Vibration.vibrate(pattern: [0, 700]);
        break;
      case 'varis':
        await Vibration.vibrate(pattern: [0, 500, 150, 150, 150, 500]);
        break;
      default: // kisa
        await Vibration.vibrate(pattern: [0, 120]);
    }
  }
}
