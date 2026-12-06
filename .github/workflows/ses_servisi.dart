// Metinden sese (TTS), konuşmadan metne (STT) ve titreşim — Türkçe / English.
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
  String dil = 'tr';
  List<String> _yereller = [];
  /// İngilizce ses verisi telefonda yoksa true (kullanıcıya indirmesi söylenir)
  bool dilSesiYok = false;
  double konusmaHizi = 0.5;

  // O anki dinleme oturumu
  Completer<String>? _bekleyen;
  String _sonKelimeler = '';
  String sonHata = '';

  void _bitir(String metin) {
    final b = _bekleyen;
    if (b != null && !b.isCompleted) b.complete(metin);
  }

  Future<void> baslat({String dil = 'tr'}) async {
    this.dil = dil;
    // Samsung/Xiaomi gibi motorlar dili değiştirse de Türkçe sesle okuyabiliyor:
    // varsa Google'ın metin okuma motorunu kullan.
    try {
      final motorlar = (await _tts.getEngines as List?)?.map((e) => e.toString()).toList() ?? [];
      if (motorlar.contains('com.google.android.tts')) await _tts.setEngine('com.google.android.tts');
    } catch (_) {}
    await _sesiAyarla();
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
      _yereller = (await _stt.locales()).map((l) => l.localeId).toList();
    }
    _yerelSec();
  }

  /// Ses tanıma dilini seç: Türkçe için tr_TR, İngilizce için en_US (yoksa ilk en_*).
  void _yerelSec() {
    String norm(String x) => x.toLowerCase().replaceAll('-', '_');
    if (dil == 'en') {
      final us = _yereller.where((l) => norm(l) == 'en_us');
      final herhangi = _yereller.where((l) => norm(l).startsWith('en'));
      _yerel = us.isNotEmpty ? us.first : (herhangi.isNotEmpty ? herhangi.first : 'en_US');
    } else {
      final tr = _yereller.where((l) => norm(l).startsWith('tr'));
      _yerel = tr.isNotEmpty ? tr.first : 'tr_TR';
    }
  }

  /// Dili değiştir: sesli okuma ve ses tanıma birlikte değişir.
  Future<void> dilAyarla(String yeni) async {
    dil = yeni;
    await _tts.stop();
    await _sesiAyarla();
    await _tts.setSpeechRate(konusmaHizi);
    _yerelSec();
  }

  /// Sesli okuma dilini VE sesini seç. Yalnızca dili değiştirmek yetmiyor: telefon Türkçe sesle
  /// İngilizce okuyup "Türk aksanı" çıkarıyor. Bu yüzden o dilin kendi sesini açıkça seçiyoruz.
  Future<void> _sesiAyarla() async {
    final hedefDil = dil == 'en' ? 'en-US' : 'tr-TR';
    dilSesiYok = false;
    try {
      final var_ = await _tts.isLanguageAvailable(hedefDil);
      if (var_ == false) dilSesiYok = true;
    } catch (_) {}
    await _tts.setLanguage(hedefDil);
    try {
      final sesler = (await _tts.getVoices as List?) ?? [];
      String norm(dynamic x) => x.toString().toLowerCase().replaceAll('_', '-');
      final adaylar = sesler.whereType<Map>().where((v) {
        final loc = norm(v['locale']);
        return dil == 'en' ? (loc == 'en-us' || loc == 'en-gb') : loc.startsWith('tr');
      }).toList();
      int puan(Map v) {
        final ad = norm(v['name']);
        final loc = norm(v['locale']);
        var p = 0;
        if (dil == 'en' && loc == 'en-us') p += 10; // Amerikan İngilizcesi öncelikli
        if (ad.contains('local')) p += 5; // internetsiz de çalışsın
        if (ad.contains('network')) p += 2;
        if (norm(v['quality']).contains('high') || norm(v['quality']).contains('very')) p += 3;
        return p;
      }
      adaylar.sort((a, b) => puan(b).compareTo(puan(a)));
      if (adaylar.isNotEmpty) {
        final v = adaylar.first;
        await _tts.setVoice({'name': v['name'].toString(), 'locale': v['locale'].toString()});
      } else if (dil == 'en') {
        dilSesiYok = true;
      }
    } catch (_) {}
  }

  /// Okunuş düzeltmeleri: İngilizce ses "HZ-72"yi "hertz seventy-two" diye okumasın.
  String okunus(String metin) {
    var t = metin.replaceAllMapped(RegExp(r'\bHZ-?(\d+)'), (m) => 'H Z ${m.group(1)}');
    if (dil == 'en') {
      t = t.replaceAll('WC', 'W C').replaceAll('Izmir Katip Celebi', 'Izmir Katip Chelebi');
    }
    return t;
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
      await _tts.speak(okunus(metin));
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
