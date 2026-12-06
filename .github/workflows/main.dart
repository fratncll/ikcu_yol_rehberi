// PATHLY — Görme engelli öğrenciler için NFC etiketli, sesli fakülte içi yol rehberi (Türkçe / English)
import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'nav_motoru.dart';
import 'nfc_servisi.dart';
import 'ses_servisi.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
  runApp(const YolRehberiApp());
}

/// Ferah turkuaz–lacivert palet (koyu) ve açık tema. Kontrastlar WCAG AA üstünde.
class Renkler {
  final Color bg, panel, panel2, cizgi, yazi, soluk, vurgu, vurgu2, vurguYazi, hedef, acil;
  final Brightness parlaklik;
  const Renkler({
    required this.bg, required this.panel, required this.panel2, required this.cizgi,
    required this.yazi, required this.soluk, required this.vurgu, required this.vurgu2,
    required this.vurguYazi, required this.hedef, required this.acil, required this.parlaklik,
  });

  static const koyu = Renkler(
    bg: Color(0xFF0B1622), panel: Color(0xFF111F2E), panel2: Color(0xFF0E1A27), cizgi: Color(0xFF1F3348),
    yazi: Color(0xFFEAF2F8), soluk: Color(0xFF8DA4B8), vurgu: Color(0xFF2DD4BF), vurgu2: Color(0xFF5EEAD4),
    vurguYazi: Color(0xFF03201C), hedef: Color(0xFF4ADE80), acil: Color(0xFFFB7185), parlaklik: Brightness.dark,
  );
  static const acik = Renkler(
    bg: Color(0xFFF2F7FA), panel: Color(0xFFFFFFFF), panel2: Color(0xFFF7FBFD), cizgi: Color(0xFFD5E2EB),
    yazi: Color(0xFF0F2233), soluk: Color(0xFF5A7184), vurgu: Color(0xFF0D9488), vurgu2: Color(0xFF14B8A6),
    vurguYazi: Color(0xFFFFFFFF), hedef: Color(0xFF16A34A), acil: Color(0xFFE11D48), parlaklik: Brightness.light,
  );
}

class YolRehberiApp extends StatefulWidget {
  const YolRehberiApp({super.key});
  @override
  State<YolRehberiApp> createState() => _YolRehberiAppState();
}

class _YolRehberiAppState extends State<YolRehberiApp> {
  bool acikTema = false;

  @override
  Widget build(BuildContext context) {
    final r = acikTema ? Renkler.acik : Renkler.koyu;
    return MaterialApp(
      title: 'PATHLY',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        brightness: r.parlaklik,
        scaffoldBackgroundColor: r.bg,
        colorScheme: ColorScheme.fromSeed(seedColor: r.vurgu, brightness: r.parlaklik)
            .copyWith(primary: r.vurgu, surface: r.panel),
        useMaterial3: true,
      ),
      home: AnaEkran(
        r: r,
        acikTema: acikTema,
        temaDegistir: (v) => setState(() => acikTema = v),
      ),
    );
  }
}

class AnaEkran extends StatefulWidget {
  final Renkler r;
  final bool acikTema;
  final ValueChanged<bool> temaDegistir;
  const AnaEkran({super.key, required this.r, required this.acikTema, required this.temaDegistir});
  @override
  State<AnaEkran> createState() => _AnaEkranState();
}

class _AnaEkranState extends State<AnaEkran> with WidgetsBindingObserver {
  final ses = SesServisi();
  late NfcServisi nfc;
  NfcDurum nfcDurum = NfcDurum.yok;
  NavMotoru? motor;
  String mesaj = '';

  // Dil: 'tr' veya 'en'. İlk açılışta telefonun diline göre seçilir, tercih kaydedilir.
  String dil = WidgetsBinding.instance.platformDispatcher.locale.languageCode == 'tr' ? 'tr' : 'en';
  bool get en => dil == 'en';
  String L(String tr, String enMetin) => en ? enMetin : tr;
  bool dinliyor = false;
  int _otomatikDinlemeSayisi = 0;

  // Önce söyle, sonra çalıştır: ilk dokunuş düğmenin adını okur, ikinci dokunuş çalıştırır
  bool onceSoyle = true;
  String? _hazirDugme;
  Timer? _hazirZaman;
  int _rotaBaslangic = 0; // ilerleme çubuğu için

  Renkler get r => widget.r;

  @override
  void initState() {
    super.initState();
    nfc = NfcServisi(
      etiketGeldi: _etiketGeldi,
      durumDegisti: (d) {
        if (mounted) setState(() => nfcDurum = d);
      },
    );
    WidgetsBinding.instance.addObserver(this);
    _hazirla();
  }

  // Arka plana geçince NFC dinlemeyi bırak, öne gelince devam et
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused) nfc.durdur();
    if (state == AppLifecycleState.resumed) nfc.devam();
  }

  bool get nfcKullanilabilir => nfcDurum == NfcDurum.hazir || nfcDurum == NfcDurum.okuyor;

  Future<void> _nfcBaslat({bool sesli = true}) async {
    final d = await nfc.baslat();
    if (d == NfcDurum.hazir || d == NfcDurum.okuyor) {
      if (sesli) {
        await _soyle(nfc.iosMu
            ? L('Telefonun NFC okuyucusu hazır. Etiket okumak için ETİKET OKUT düğmesine dokunun, sonra telefonun üst kısmını etikete yaklaştırın.',
                'The NFC reader is ready. Tap SCAN TAG, then hold the top of your phone near the tag.')
            : L('Telefonun NFC okuyucusu hazır. Telefonun arka yüzünü bulunduğunuz yerdeki etikete yaklaştırın.',
                'The NFC reader is ready. Hold the back of your phone near the tag where you are.'),
            titresim: 'varis');
      }
    } else if (sesli) {
      await _soyle(
          L('Telefonun NFC özelliği kapalı ya da yok. Telefon ayarlarından NFC\'yi açıp ETİKET OKUT düğmesine dokunun.',
              'NFC is turned off or not available. Turn on NFC in your phone settings, then tap SCAN TAG.'),
          titresim: 'uyari');
    }
  }

  Future<void> _hazirla() async {
    try {
      final p = await SharedPreferences.getInstance();
      dil = p.getString('dil') ?? dil;
      onceSoyle = p.getBool('onceSoyle') ?? onceSoyle;
    } catch (_) {}
    final json = await rootBundle.loadString('assets/harita.json');
    motor = NavMotoru(jsonDecode(json), dil: dil);
    await ses.baslat(dil: dil);
    if (mounted) setState(() {});
    if (!ses.sttHazir) {
      await _soyle(L('Uyarı: Ses tanıma kullanılamıyor. Mikrofon iznini ve Google ses hizmetlerini kontrol edin.',
          'Warning: Speech recognition is not available. Check the microphone permission and Google speech services.'));
    }
    // Uygulama bir etikete dokunulunca açıldıysa (Android) tanıtımı atla, doğrudan konumu söyle
    final baslangicEtiketi = await _baslangicEtiketiAl();
    if (baslangicEtiketi != null) {
      await _nfcBaslat(sesli: false);
      await _etiketGeldi(baslangicEtiketi);
      return;
    }
    await _soyle(L('PATHLY açıldı.', 'PATHLY is ready.'));
    await _nfcBaslat();
  }

  /// Dili değiştirir: arayüz, sesli okuma, ses tanıma ve rota mesajları birlikte değişir.
  Future<void> _dilDegistir(String yeni) async {
    if (yeni == dil) return;
    setState(() => dil = yeni);
    motor?.dil = yeni;
    await ses.dilAyarla(yeni);
    try {
      (await SharedPreferences.getInstance()).setString('dil', yeni);
    } catch (_) {}
    if (ses.dilSesiYok && yeni == 'en') {
      await _soyle('Language set to English. Your phone has no English voice installed, so the accent may sound wrong. '
          'Open phone Settings, Text-to-speech, Google, and download the English United States voice.');
    } else {
      await _soyle(L('Dil Türkçe olarak ayarlandı.', 'Language set to English.'));
    }
  }

  /// Android: uygulama kapalıyken etiket okutulursa sistem uygulamayı açar ve etiketi buraya iletir.
  static const _nfcKanal = MethodChannel('ikcu/nfc_baslangic');

  Future<String?> _baslangicEtiketiAl() async {
    try {
      // Uygulama açıkken arka plandan gelen etiketler (onNewIntent)
      _nfcKanal.setMethodCallHandler((c) async {
        if (c.method == 'etiket' && c.arguments is String) await _etiketGeldi(c.arguments as String);
      });
      return await _nfcKanal.invokeMethod<String>('bekleyenEtiket');
    } catch (_) {
      return null; // iOS'ta bu kanal yok
    }
  }

  Future<void> _soyle(String m, {String? titresim}) async {
    if (!mounted) return;
    setState(() => mesaj = m);
    ses.titret(titresim);
    await ses.konus(m);
  }

  Future<void> _etiketGeldi(String uid) async {
    if (motor == null) return;
    if (dinliyor) await ses.dinlemeyiDurdur();
    _otomatikDinlemeSayisi = 0;
    await _isle(motor!.etiketOkundu(uid));
  }

  // ---- Sonuç işleme ----
  Future<void> _isle(Sonuc s) async {
    await _soyle(s.mesaj, titresim: s.titresim);
    if (s.dinle && _otomatikDinlemeSayisi < 2) {
      _otomatikDinlemeSayisi++;
      await _dinleVeIsle(otomatik: true);
    }
  }

  Future<void> _dinleVeIsle({bool otomatik = false}) async {
    if (motor == null || dinliyor) return;
    if (!otomatik) _otomatikDinlemeSayisi = 0;
    if (!ses.sttHazir) {
      await _soyle(L('Ses tanıma kullanılamıyor.', 'Speech recognition is not available.'), titresim: 'uyari');
      return;
    }
    HapticFeedback.mediumImpact();
    setState(() {
      dinliyor = true;
      mesaj = L('Dinliyorum...', 'Listening...');
    });
    final metin = await ses.dinle();
    if (!mounted) return;
    setState(() => dinliyor = false);
    if (metin.trim().isEmpty) {
      final h = ses.sonHata;
      final neden = h.contains('permission')
          ? L(' Mikrofon izni kapalı görünüyor, telefon ayarlarından izin verin.',
              ' The microphone permission seems to be off, allow it in your phone settings.')
          : (h.contains('network') || h.contains('server'))
              ? L(' Ses tanıma için internet bağlantısı gerekiyor.', ' Speech recognition needs an internet connection.')
              : h.contains('busy')
                  ? L(' Ses tanıma meşgul, birkaç saniye sonra tekrar deneyin.', ' Speech recognition is busy, try again in a few seconds.')
                  : L(' Telefonu ağzınıza biraz daha yaklaştırıp tekrar deneyin.', ' Hold the phone a little closer to your mouth and try again.');
      await _soyle('${L('Sizi duyamadım.', "I couldn't hear you.")}$neden', titresim: 'uyari');
      return;
    }
    // Sesle dil değiştirme: "English" / "İngilizce" / "Türkçe" / "Turkish"
    final nm = normalizeTr(metin);
    if (RegExp(r'\b(english|ingilizce)\b').hasMatch(nm)) return _dilDegistir('en');
    if (RegExp(r'\b(turkce|turkish)\b').hasMatch(nm)) return _dilDegistir('tr');
    await _isle(motor!.komut(metin));
  }

  // ---- Yanlış düğmeye basmayı önleme ----
  void _hazirIptal() {
    _hazirZaman?.cancel();
    if (_hazirDugme != null && mounted) setState(() => _hazirDugme = null);
  }

  void _dugmeDokun(String id, String ad, String aciklama, VoidCallback calistir) {
    // TalkBack açıksa zaten "dokun = oku, çift dokun = çalıştır" yapıyor; ikinci kez sormayalım
    final talkBackAcik = MediaQuery.of(context).accessibleNavigation;
    if (!onceSoyle || talkBackAcik) {
      _hazirIptal();
      calistir();
      return;
    }
    if (_hazirDugme == id) {
      _hazirIptal();
      ses.titret('kisa');
      calistir();
      return;
    }
    _hazirZaman?.cancel();
    setState(() => _hazirDugme = id);
    HapticFeedback.selectionClick();
    ses.konus(L('$ad düğmesi. $aciklama Çalıştırmak için tekrar dokunun.', '$ad button. $aciklama Tap again to use it.'));
    _hazirZaman = Timer(const Duration(seconds: 6), () {
      if (mounted) setState(() => _hazirDugme = null);
    });
  }

  // ---- Arayüz ----
  String get _nfcYazi => switch (nfcDurum) {
        NfcDurum.okuyor => L('Telefon NFC dinliyor', 'NFC is listening'),
        NfcDurum.hazir => L('Telefon NFC hazır', 'NFC is ready'),
        NfcDurum.kapali => L('Telefon NFC kapalı veya yok', 'NFC is off or not available'),
        NfcDurum.yok => L('Telefon NFC kontrol ediliyor', 'Checking NFC'),
      };

  /// Durum satırında gösterilecek okuyucu bilgisi
  String get _okuyucuYazi => _nfcYazi;

  double get _ilerleme {
    final m = motor;
    if (m == null) return 0;
    if (m.hedef == null) {
      if (_rotaBaslangic > 0) _rotaBaslangic = -1; // hedefe varıldı
      return _rotaBaslangic == -1 ? 1 : 0;
    }
    if (_rotaBaslangic <= 0 || _rotaBaslangic < m.rota.length) _rotaBaslangic = m.rota.length;
    if (_rotaBaslangic <= 1) return 0;
    return (1 - (m.rota.length - 1) / (_rotaBaslangic - 1)).clamp(0.04, 1.0);
  }

  @override
  Widget build(BuildContext context) {
    final m = motor;
    final konumAd = m?.konum != null ? m!.ad(m.konum!) : L('Bilinmiyor', 'Unknown');
    final hedefId = m?.hedef ?? m?.bekleyenHedef;
    final hedefAd = hedefId != null ? m!.ad(hedefId) : '—';
    final kalan = m?.kalanNokta ?? 0;

    return Scaffold(
      appBar: AppBar(
        backgroundColor: r.panel2,
        surfaceTintColor: Colors.transparent,
        titleSpacing: 16,
        title: Row(
          children: [
            Container(
              width: 34,
              height: 34,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                gradient: LinearGradient(colors: [r.vurgu, r.vurgu2]),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(Icons.near_me_rounded, color: r.vurguYazi, size: 20),
            ),
            const SizedBox(width: 10),
            Text('PATHLY', style: TextStyle(color: r.yazi, fontWeight: FontWeight.w900, fontSize: 20, letterSpacing: 2)),
          ],
        ),
        actions: [
          // Telefon NFC durumu (iOS'ta dokununca okuma başlar)
          Semantics(
            label: '$_nfcYazi. ${nfc.iosMu ? L('Etiket okumak için dokunun.', 'Tap to scan a tag.') : L('Durumu duymak için dokunun.', 'Tap to hear the status.')}',
            button: true,
            excludeSemantics: true,
            child: IconButton(
              iconSize: 30,
              icon: Icon(Icons.nfc, color: nfcKullanilabilir ? r.hedef : r.soluk),
              onPressed: () => _dugmeDokun('nfc', L('Telefon NFC', 'Phone NFC'), '$_nfcYazi.', () async {
                if (!nfcKullanilabilir) {
                  await _nfcBaslat();
                } else if (nfc.iosMu) {
                  await nfc.tekOkuma();
                } else {
                  await _soyle(L('Telefonun NFC okuyucusu açık. Telefonun arka yüzünü etikete yaklaştırın.',
                      'The NFC reader is on. Hold the back of your phone near the tag.'));
                }
              }),
            ),
          ),
          Semantics(
            label: L('Kat planı', 'Floor plan'),
            button: true,
            excludeSemantics: true,
            child: IconButton(
              iconSize: 28,
              icon: Icon(Icons.map_outlined, color: r.vurgu),
              onPressed: _planAc,
            ),
          ),
          Semantics(
            label: L('Ayarlar ve test paneli', 'Settings and test panel'),
            button: true,
            excludeSemantics: true,
            child: IconButton(
              iconSize: 28,
              icon: Icon(Icons.tune, color: r.vurgu),
              onPressed: _testPaneli,
            ),
          ),
        ],
      ),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Son mesaj
              Semantics(
                liveRegion: true,
                child: Container(
                  constraints: const BoxConstraints(minHeight: 140),
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: r.panel,
                    border: Border.all(color: r.vurgu, width: 2.5),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(mesaj, style: TextStyle(fontSize: 22, color: r.yazi, height: 1.35)),
                ),
              ),
              const SizedBox(height: 10),
              ExcludeSemantics(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(99),
                      child: LinearProgressIndicator(
                        value: _ilerleme,
                        minHeight: 8,
                        backgroundColor: r.cizgi,
                        valueColor: AlwaysStoppedAnimation(m?.acilMod == true ? r.acil : r.vurgu),
                      ),
                    ),
                    const SizedBox(height: 6),
                    Row(
                      children: [
                        Expanded(
                          child: Text('${L('Konum', 'Location')}: $konumAd',
                              overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 14, color: r.soluk)),
                        ),
                        Text(kalan > 0 ? L('$kalan etiket kaldı', '$kalan ${kalan == 1 ? 'tag' : 'tags'} left') : _okuyucuYazi,
                            style: TextStyle(fontSize: 14, color: r.soluk)),
                      ],
                    ),
                    Text('${L('Hedef', 'Destination')}: $hedefAd',
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 15, color: r.yazi, fontWeight: FontWeight.w600)),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              // Büyük konuş düğmesi
              // İki büyük düğme: solda ETİKET OKUT (NFC), sağda KONUŞ
              Expanded(
                child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  Expanded(child: _nfcDugmesi()),
                  const SizedBox(width: 12),
                  Expanded(child: _konusDugmesi()),
                ]),
              ),
              const SizedBox(height: 12),
              SizedBox(
                height: 92,
                child: Row(children: [
                  Expanded(child: _kucukDugme('tekrar', L('TEKRAR', 'REPEAT'), Icons.replay, L('Tekrar', 'Repeat'),
                      L('Son talimatı tekrar dinlersiniz.', 'Hear the last instruction again.'), () {
                    _soyle(motor?.sonMesaj.isNotEmpty == true ? motor!.sonMesaj : L('Henüz bir talimat yok.', 'There are no instructions yet.'));
                  })),
                  const SizedBox(width: 10),
                  Expanded(child: _kucukDugme('nerede', L('NEREDEYİM', 'WHERE AM I'), Icons.place, L('Neredeyim', 'Where am I'),
                      L('Bulunduğunuz yeri söyler.', 'Tells you where you are.'), () {
                    if (motor != null) _isle(motor!.komut('neredeyim'));
                  })),
                ]),
              ),
              const SizedBox(height: 10),
              SizedBox(
                height: 92,
                child: Row(children: [
                  Expanded(child: _kucukDugme('cevre', L('ÇEVREM', 'AROUND ME'), Icons.radar, L('Çevrem', 'Around me'),
                      L('Etrafınızdaki odaları ve yönlerini söyler.', 'Tells you the rooms around you and their directions.'), () {
                    if (motor != null) _isle(motor!.cevre());
                  })),
                  const SizedBox(width: 10),
                  Expanded(child: _kucukDugme('acil', L('ACİL ÇIKIŞ', 'EMERGENCY EXIT'), Icons.warning_amber_rounded, L('Acil çıkış', 'Emergency exit'),
                      L('Sizi en yakın çıkışa yönlendirir.', 'Guides you to the nearest exit.'), () {
                    if (motor != null) {
                      _otomatikDinlemeSayisi = 99;
                      _isle(motor!.cikisRotasi());
                    }
                  }, renk: r.acil)),
                ]),
              ),
              const SizedBox(height: 10),
              SizedBox(
                height: 70,
                child: _durdurDugmesi(),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _konusDugmesi() {
    final hazir = _hazirDugme == 'konus';
    return Semantics(
      button: true,
      label: dinliyor
          ? L('Dinleniyor. Durdurmak için dokunun.', 'Listening. Tap to stop.')
          : L('Konuş. Gitmek istediğiniz yeri söylemek için dokunun.', 'Speak. Tap to say where you want to go.'),
      excludeSemantics: true,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(26),
          onTap: dinliyor
              ? ses.dinlemeyiDurdur
              : () => _dugmeDokun('konus', L('Konuş', 'Speak'), L('Gitmek istediğiniz yeri söylersiniz.', 'Say where you want to go.'),
                  () => _dinleVeIsle()),
          child: Ink(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: dinliyor ? [const Color(0xFFFDA4AF), r.acil] : [r.vurgu2, r.vurgu],
              ),
              borderRadius: BorderRadius.circular(26),
              border: hazir ? Border.all(color: r.yazi, width: 5) : null,
            ),
            child: Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (hazir) _rozet(L('TEKRAR DOKUN', 'TAP AGAIN'), r.vurguYazi, r.vurgu2),
                  Icon(dinliyor ? Icons.hearing : Icons.mic, size: 72, color: dinliyor ? Colors.white : r.vurguYazi),
                  const SizedBox(height: 4),
                  Text(dinliyor ? L('DİNLİYOR', 'LISTENING') : L('KONUŞ', 'SPEAK'),
                      textAlign: TextAlign.center,
                      style: TextStyle(
                          fontSize: 30,
                          fontWeight: FontWeight.w900,
                          letterSpacing: 1,
                          color: dinliyor ? Colors.white : r.vurguYazi)),
                  Text(dinliyor ? L('Durdurmak için dokun', 'Tap to stop') : L('Gideceğin yeri söyle', 'Say where to go'),
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 14, color: (dinliyor ? Colors.white : r.vurguYazi).withOpacity(.8))),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// DURDUR: konuşma/dinleme varsa anında susturur (soru sormadan, çünkü acil bir ihtiyaç).
  /// Sessizken ve rota varsa: önce adını söyler, ikinci dokunuşta navigasyonu bitirir.
  void _durdur() async {
    final m = motor;
    // "Durdur düğmesi..." duyurusu sürerken gelen ikinci dokunuş = onay
    if (_hazirDugme == 'durdur' && m != null) {
      _hazirIptal();
      await ses.sustur();
      ses.titret('kisa');
      _rotaBaslangic = 0;
      _isle(m.komut('iptal'));
      return;
    }
    if (ses.konusuyor || dinliyor) {
      _hazirIptal();
      _otomatikDinlemeSayisi = 99; // susturulan sorudan sonra mikrofon açılmasın
      HapticFeedback.heavyImpact();
      if (dinliyor) await ses.dinlemeyiDurdur();
      await ses.sustur();
      if (mounted) setState(() => dinliyor = false);
      return;
    }
    if (m == null) return;
    if (m.hedef == null && m.bekleyenHedef == null) {
      _hazirIptal();
      ses.konus(L('Durdur düğmesi. Konuşmayı susturur. Şu an aktif rota yok.',
          'Stop button. It silences speech. There is no active route right now.'));
      return;
    }
    _dugmeDokun('durdur', L('Durdur', 'Stop'), L('Navigasyonu bitirir.', 'Ends navigation.'), () {
      _rotaBaslangic = 0;
      _isle(m.komut('iptal'));
    });
  }

  Widget _durdurDugmesi() {
    final hazir = _hazirDugme == 'durdur';
    final rotaVar = motor?.hedef != null;
    return Semantics(
      button: true,
      label: L('Durdur. Konuşmayı hemen susturur. Sessizken navigasyonu bitirir.',
          'Stop. Silences speech immediately. When silent, ends navigation.'),
      excludeSemantics: true,
      child: OutlinedButton(
        style: OutlinedButton.styleFrom(
          side: BorderSide(color: hazir ? r.yazi : r.soluk, width: hazir ? 5 : 2.5),
          backgroundColor: hazir ? r.yazi.withOpacity(.10) : r.panel,
          foregroundColor: r.yazi,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        ),
        onPressed: _durdur,
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            hazir ? _rozet(L('TEKRAR DOKUN', 'TAP AGAIN'), r.yazi, r.panel) : Icon(Icons.stop_rounded, size: 34, color: r.yazi),
            const SizedBox(width: 10),
            Text(rotaVar ? L('DURDUR / BİTİR', 'STOP / END') : L('DURDUR', 'STOP'),
                style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w800)),
          ],
        ),
      ),
    );
  }

  /// Büyük ETİKET OKUT düğmesi. Android'de NFC zaten sürekli dinler; düğme okumanın açık olduğunu
  /// sesle doğrular (kapalıysa yeniden açmayı dener). iPhone'da okuma penceresini açar.
  Widget _nfcDugmesi() {
    final hazir = _hazirDugme == 'nfc_buyuk';
    final acik = nfcKullanilabilir;
    final okuyor = nfcDurum == NfcDurum.okuyor;
    final c = acik ? r.vurgu : r.soluk;
    return Semantics(
      button: true,
      label: L('Etiket okut. $_nfcYazi. Telefonun arka yüzünü duvardaki etikete yaklaştırın.',
          'Scan tag. $_nfcYazi. Hold the back of your phone near the tag on the wall.'),
      excludeSemantics: true,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(26),
          onTap: () => _dugmeDokun('nfc_buyuk', L('Etiket okut', 'Scan tag'),
              nfc.iosMu ? L('Okumayı başlatır.', 'Starts scanning.') : L('Telefonun arka yüzünü etikete yaklaştırın.', 'Hold the back of your phone near the tag.'),
              () async {
            if (!acik) {
              await _nfcBaslat();
            } else if (nfc.iosMu) {
              await nfc.tekOkuma();
            } else {
              await nfc.devam();
              await _soyle(L('Okumaya hazırım. Telefonun arka yüzünü duvardaki etikete yaklaştırın.',
                  'Ready to scan. Hold the back of your phone near the tag on the wall.'));
            }
          }),
          child: Ink(
            decoration: BoxDecoration(
              color: r.panel,
              borderRadius: BorderRadius.circular(26),
              border: Border.all(color: hazir ? r.yazi : c, width: hazir ? 6 : 4),
            ),
            child: Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (hazir) _rozet(L('TEKRAR DOKUN', 'TAP AGAIN'), r.yazi, r.panel),
                  Icon(Icons.nfc, size: 72, color: c),
                  const SizedBox(height: 4),
                  Text(L('ETİKET\nOKUT', 'SCAN\nTAG'),
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 26, height: 1.05, fontWeight: FontWeight.w900, color: r.yazi)),
                  const SizedBox(height: 4),
                  Text(
                      !acik
                          ? L('NFC kapalı', 'NFC is off')
                          : okuyor
                              ? L('Dinliyor', 'Listening')
                              : (nfc.iosMu ? L('Dokun ve yaklaştır', 'Tap, then hold near') : L('Hazır', 'Ready')),
                      style: TextStyle(fontSize: 14, color: acik ? r.vurgu : r.acil, fontWeight: FontWeight.w700)),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _rozet(String yazi, Color zemin, Color metin) => Container(
        margin: const EdgeInsets.only(bottom: 6),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
        decoration: BoxDecoration(color: zemin, borderRadius: BorderRadius.circular(99)),
        child: Text(yazi, style: TextStyle(color: metin, fontSize: 12, fontWeight: FontWeight.w900, letterSpacing: .6)),
      );

  Widget _kucukDugme(String id, String yazi, IconData ikon, String ad, String aciklama, VoidCallback f, {Color? renk}) {
    final hazir = _hazirDugme == id;
    final c = renk ?? r.vurgu;
    return Semantics(
      button: true,
      label: '$ad. $aciklama',
      excludeSemantics: true,
      child: OutlinedButton(
        style: OutlinedButton.styleFrom(
          side: BorderSide(color: hazir ? r.yazi : c, width: hazir ? 5 : 2.5),
          backgroundColor: hazir ? c.withOpacity(.14) : r.panel,
          foregroundColor: renk ?? r.yazi,
          padding: const EdgeInsets.symmetric(horizontal: 6),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        ),
        onPressed: () => _dugmeDokun(id, ad, aciklama, f),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            hazir ? _rozet(L('TEKRAR DOKUN', 'TAP AGAIN'), r.yazi, r.panel) : Icon(ikon, size: 30, color: c),
            const SizedBox(height: 2),
            Text(yazi,
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w800)),
          ],
        ),
      ),
    );
  }

  void _planAc() {
    final m = motor;
    if (m == null) return;
    Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => PlanSayfasi(motor: m, r: r, etiketOkut: (id) => _etiketGeldi('ID:$id'), L: L),
    )).then((_) {
      if (mounted) setState(() {});
    });
  }

  // Ayarlar ve donanımsız deneme (öğretmen / geliştirici için)
  void _testPaneli() {
    final m = motor;
    if (m == null) return;
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: r.panel,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheet) => DraggableScrollableSheet(
          expand: false,
          initialChildSize: 0.8,
          builder: (ctx, scroll) => ListView(
            controller: scroll,
            padding: const EdgeInsets.all(16),
            children: [
              Text(L('Ayarlar', 'Settings'), style: TextStyle(color: r.vurgu, fontSize: 20, fontWeight: FontWeight.w700)),
              const SizedBox(height: 12),
              Text(L('Dil / Language', 'Language / Dil'), style: TextStyle(color: r.yazi, fontSize: 16)),
              const SizedBox(height: 6),
              SegmentedButton<String>(
                segments: const [
                  ButtonSegment(value: 'tr', label: Text('Türkçe')),
                  ButtonSegment(value: 'en', label: Text('English')),
                ],
                selected: {dil},
                onSelectionChanged: (s) async {
                  Navigator.pop(ctx);
                  await _dilDegistir(s.first);
                },
              ),
              const SizedBox(height: 14),
              TextField(
                decoration: InputDecoration(
                  labelText: L('Komutu yazarak dene (ör. hz 72, evet, çevrem)', 'Try a command by typing (e.g. hz 72, yes, around me)'),
                  border: const OutlineInputBorder(),
                ),
                textInputAction: TextInputAction.send,
                onSubmitted: (t) {
                  if (t.trim().isEmpty) return;
                  Navigator.pop(ctx);
                  _isle(m.komut(t));
                },
              ),
              const SizedBox(height: 8),
              Text(L('Konuşma hızı', 'Speech rate'), style: TextStyle(color: r.yazi, fontSize: 16)),
              Slider(
                value: ses.konusmaHizi,
                min: 0.2,
                max: 0.9,
                divisions: 7,
                label: ses.konusmaHizi.toStringAsFixed(1),
                onChanged: (v) async {
                  await ses.hiziAyarla(v);
                  setSheet(() {});
                },
              ),
              ListTile(
                leading: Icon(Icons.nfc, color: nfcKullanilabilir ? r.hedef : r.acil),
                title: Text(_nfcYazi),
                subtitle: Text(nfcKullanilabilir
                    ? L('Etiketler telefonla doğrudan okunur.', 'Tags are read directly by the phone.')
                    : L('Telefon ayarlarından NFC\'yi açıp "Yeniden dene"ye dokunun.', 'Turn on NFC in phone settings, then tap "Try again".')),
                trailing: nfcKullanilabilir
                    ? null
                    : TextButton(
                        onPressed: () async {
                          Navigator.pop(ctx);
                          await _nfcBaslat();
                        },
                        child: Text(L('Yeniden dene', 'Try again')),
                      ),
              ),
              SwitchListTile(
                title: Text(L('Açık tema', 'Light theme')),
                subtitle: Text(L('Az gören kullanıcılar için açık zemin', 'Light background for low-vision users')),
                value: widget.acikTema,
                onChanged: (v) {
                  widget.temaDegistir(v);
                  Navigator.pop(ctx);
                },
              ),
              SwitchListTile(
                title: Text(L('Önce düğme adını söyle', 'Say the button name first')),
                subtitle: Text(L('İlk dokunuş okur, ikinci dokunuş çalıştırır (TalkBack açıkken otomatik kapanır)',
                    'First tap reads it, second tap uses it (turns off automatically with TalkBack)')),
                value: onceSoyle,
                onChanged: (v) {
                  setState(() => onceSoyle = v);
                  setSheet(() {});
                  SharedPreferences.getInstance().then((p) => p.setBool('onceSoyle', v)).catchError((_) => false);
                },
              ),
              SwitchListTile(
                title: Text(L('Hedefi onaylat', 'Confirm destination')),
                subtitle: Text(L('"Hedef: ... Onaylıyor musunuz?" sorusu', 'Asks "Destination: ... Do you confirm?"')),
                value: m.onayIste,
                onChanged: (v) {
                  setState(() => m.onayIste = v);
                  setSheet(() {});
                },
              ),
              Divider(color: r.cizgi),
              Text(L('Etiket simülasyonu (okuyucu olmadan test)', 'Tag simulation (test without a tag)'),
                  style: TextStyle(color: r.vurgu, fontSize: 18, fontWeight: FontWeight.w700)),
              for (final k in m.katlar) ...[
                Padding(
                  padding: const EdgeInsets.only(top: 12, bottom: 4),
                  child: Text((en ? (k['ad_en'] ?? k['ad']) : k['ad']) as String,
                      style: TextStyle(color: r.soluk, fontSize: 15, fontWeight: FontWeight.bold)),
                ),
                for (final n in m.sirali.where((n) => n.kat == k['no'] && m.etiketli(n.id)))
                  ListTile(
                    leading: Icon(
                      n.id == m.konum
                          ? Icons.my_location
                          : n.cikis
                              ? Icons.exit_to_app
                              : n.tip == 'asansor'
                                  ? Icons.elevator
                                  : n.tip == 'merdiven'
                                      ? Icons.stairs
                                      : Icons.nfc,
                      color: n.id == m.hedef ? r.hedef : (n.cikis ? r.acil : r.vurgu),
                    ),
                    title: Text(m.ad(n.id), style: const TextStyle(fontSize: 17)),
                    subtitle: Text('${L('Etiket', 'Tag')}: ${n.etiket.isNotEmpty ? n.etiket : '…/?e=${n.id}'}'),
                    onTap: () {
                      Navigator.pop(ctx);
                      _etiketGeldi('ID:${n.id}');
                    },
                  ),
              ],
              Divider(color: r.cizgi),
              ListTile(
                leading: Icon(Icons.restart_alt, color: r.acil),
                title: Text(L('Navigasyonu sıfırla', 'Reset navigation')),
                onTap: () {
                  Navigator.pop(ctx);
                  m.sifirla();
                  _rotaBaslangic = 0;
                  _soyle(L('Sıfırlandı. Bulunduğunuz yerdeki etiketi okutun.', 'Reset. Scan the tag where you are.'));
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    nfc.durdur();
    _hazirZaman?.cancel();
    super.dispose();
  }
}


// ===================== KAT PLANI =====================
/// Zemin kat planı: kemer şeklindeki bina, odalar, NFC etiketli noktalar, rota ve kullanıcının yeri.
/// Yakınlaştırmak için iki parmakla açın. Etiketli noktaya dokunmak = o etiketi okutmak (deneme için).
class PlanSayfasi extends StatefulWidget {
  final NavMotoru motor;
  final Renkler r;
  final Future<void> Function(String id) etiketOkut;
  final String Function(String tr, String en) L;
  const PlanSayfasi({super.key, required this.motor, required this.r, required this.etiketOkut, required this.L});
  @override
  State<PlanSayfasi> createState() => _PlanSayfasiState();
}

class _PlanSayfasiState extends State<PlanSayfasi> {
  // Çizim alanı (metre): bina merkezi = iç avlunun ortası
  static const double vx = -66, vy = -71, vw = 140, vh = 70;

  @override
  Widget build(BuildContext context) {
    final r = widget.r, m = widget.motor, L = widget.L;
    final konum = m.konum != null ? m.ad(m.konum!) : L('Bilinmiyor', 'Unknown');
    final hedefId = m.hedef ?? m.bekleyenHedef;
    return Scaffold(
      appBar: AppBar(
        backgroundColor: r.panel2,
        title: Text(L('Zemin kat planı', 'Ground floor plan'), style: TextStyle(color: r.yazi, fontWeight: FontWeight.w700)),
        iconTheme: IconThemeData(color: r.vurgu),
      ),
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
              child: Text('${L('Konum', 'Location')}: $konum\n${L('Hedef', 'Destination')}: ${hedefId != null ? m.ad(hedefId) : '—'}',
                  style: TextStyle(color: r.yazi, fontSize: 16, height: 1.4)),
            ),
            Expanded(
              child: LayoutBuilder(builder: (ctx, c) {
                final olcek = math.min(c.maxWidth / vw, c.maxHeight / vh);
                final w = vw * olcek, h = vh * olcek;
                return InteractiveViewer(
                  minScale: 1,
                  maxScale: 6,
                  child: Center(
                    child: GestureDetector(
                      onTapUp: (d) => _dokun(d.localPosition, olcek),
                      child: CustomPaint(
                        size: Size(w, h),
                        painter: _PlanCizici(m, r, olcek, m.en),
                      ),
                    ),
                  ),
                );
              }),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
              child: Wrap(spacing: 14, runSpacing: 6, children: [
                _lejant(r.vurgu, L('Siz', 'You')),
                _lejant(r.hedef, L('Hedef', 'Destination')),
                _lejant(const Color(0xFF60A5FA), L('NFC etiketi (dokun = okut)', 'NFC tag (tap = scan)')),
                _lejant(r.soluk, L('Etiketsiz ara nokta', 'Waypoint without tag')),
              ]),
            ),
          ],
        ),
      ),
    );
  }

  Widget _lejant(Color c, String t) => Row(mainAxisSize: MainAxisSize.min, children: [
        Container(width: 12, height: 12, decoration: BoxDecoration(color: c, shape: BoxShape.circle)),
        const SizedBox(width: 6),
        Text(t, style: TextStyle(color: widget.r.soluk, fontSize: 13)),
      ]);

  Future<void> _dokun(Offset p, double olcek) async {
    final m = widget.motor;
    String? enYakin;
    double enD = double.infinity;
    for (final n in m.sirali) {
      if (!m.etiketli(n.id)) continue;
      final q = Offset((n.x - vx) * olcek, (-n.y - vy) * olcek);
      final d = (q - p).distance;
      if (d < enD) {
        enD = d;
        enYakin = n.id;
      }
    }
    if (enYakin != null && enD < 28) {
      await widget.etiketOkut(enYakin);
      if (mounted) setState(() {});
    }
  }
}

class _PlanCizici extends CustomPainter {
  final NavMotoru m;
  final Renkler r;
  final double s; // metre -> piksel
  final bool en;
  _PlanCizici(this.m, this.r, this.s, this.en);

  static const _enEtiket = {
    'B.Merd': 'W.Stairs', 'Orta Merd.': 'Stairs', 'Avlu ↓': 'Yard ↓', 'D.Merd': 'E.Stairs', 'Merd.': 'Stairs',
    'HZ-69 Konferans': 'HZ-69 Conf.', 'Hol': 'Hall', 'Fuaye (HZ-82)': 'Foyer (HZ-82)', 'Asn.': 'Lift',
  };
  String _odaAdi(String a) => en ? (_enEtiket[a] ?? a) : a;

  static const double vx = _PlanSayfasiState.vx, vy = _PlanSayfasiState.vy;

  Offset _p(double x, double yYukari) => Offset((x - vx) * s, (-yYukari - vy) * s);
  Offset _kutup(double aci, double rr) {
    final t = aci * math.pi / 180;
    return _p(rr * math.sin(t), rr * math.cos(t));
  }

  /// Halka dilimi: açılar kuzeyden saat yönünde (derece), yarıçaplar metre
  Path _dilim(double a1, double a2, double r1, double r2) {
    final merkez = _p(0, 0);
    double k(double a) => (a - 90) * math.pi / 180; // kuzey=0 -> tuvalde x ekseninden açı
    final p = Path()..moveTo(_kutup(a1, r2).dx, _kutup(a1, r2).dy);
    p.arcTo(Rect.fromCircle(center: merkez, radius: r2 * s), k(a1), k(a2) - k(a1), false);
    p.lineTo(_kutup(a2, r1).dx, _kutup(a2, r1).dy);
    p.arcTo(Rect.fromCircle(center: merkez, radius: r1 * s), k(a2), k(a1) - k(a2), false);
    p.close();
    return p;
  }

  void _yazi(Canvas c, String t, Offset o, double boy, Color renk, {double aci = 0, bool kalin = false}) {
    final tp = TextPainter(
      text: TextSpan(text: t, style: TextStyle(color: renk, fontSize: boy, fontWeight: kalin ? FontWeight.w700 : FontWeight.w500)),
      textDirection: TextDirection.ltr,
      textAlign: TextAlign.center,
    )..layout();
    c.save();
    c.translate(o.dx, o.dy);
    c.rotate(aci * math.pi / 180);
    tp.paint(c, Offset(-tp.width / 2, -tp.height / 2));
    c.restore();
  }

  @override
  void paint(Canvas c, Size size) {
    final ciz = (m.harita['cizim'] ?? {}) as Map;
    final hedef = m.hedef ?? m.bekleyenHedef;
    final dolgu = Paint()..style = PaintingStyle.fill;
    final cizgi = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1;

    // İç avlu
    c.drawPath(_dilim(-84, 82, 16, 37), dolgu..color = r.panel);
    _yazi(c, en ? 'COURTYARD' : 'İÇ AVLU', _p(0, 18), 3.0 * s, r.soluk);

    // Koridor
    final kor = ciz['koridor'] as Map?;
    if (kor != null) {
      final a = (kor['a'] as List).cast<num>(), rr = (kor['r'] as List).cast<num>();
      c.drawPath(_dilim(a[0].toDouble(), a[1].toDouble(), rr[0].toDouble(), rr[1].toDouble()),
          dolgu..color = r.vurgu.withOpacity(.16));
    }

    // Odalar
    for (final o in (ciz['odalar'] as List? ?? [])) {
      final a = (o['a'] as List).cast<num>(), rr = (o['r'] as List).cast<num>();
      final a1 = a[0].toDouble(), a2 = a[1].toDouble(), r1 = rr[0].toDouble(), r2 = rr[1].toDouble();
      final hd = o['id'] != null && o['id'] == hedef;
      final tur = o['tur'];
      final renk = hd
          ? r.hedef.withOpacity(.30)
          : (tur == 'merdiven' || tur == 'asansor')
              ? const Color(0xFFA78BFA).withOpacity(.22)
              : tur == 'wc'
                  ? const Color(0xFF60A5FA).withOpacity(.18)
                  : tur == 'fuaye'
                      ? r.vurgu.withOpacity(.10)
                      : r.panel;
      final yol = _dilim(a1, a2, r1, r2);
      c.drawPath(yol, dolgu..color = renk);
      c.drawPath(
          yol,
          cizgi
            ..color = hd ? r.hedef : r.cizgi
            ..strokeWidth = hd ? 2.0 : 1.0);
      final am = (a1 + a2) / 2, rm = (r1 + r2) / 2;
      _yazi(c, _odaAdi(o['ad'] as String), _kutup(am, rm), ((a2 - a1) < 9 ? 1.7 : 2.4) * s, hd ? r.hedef : r.yazi,
          aci: am, kalin: hd);
    }

    // Rota
    if (m.rota.length > 1) {
      final p = Path();
      for (var i = 0; i < m.rota.length; i++) {
        final n = m.noktalar[m.rota[i]]!;
        final q = _p(n.x, n.y);
        if (i == 0) {
          p.moveTo(q.dx, q.dy);
        } else {
          p.lineTo(q.dx, q.dy);
        }
      }
      c.drawPath(
          p,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.1 * s
            ..strokeCap = StrokeCap.round
            ..strokeJoin = StrokeJoin.round
            ..color = r.vurgu);
    }

    // Noktalar
    for (final n in m.sirali) {
      final q = _p(n.x, n.y);
      final etiketli = m.etiketli(n.id);
      final renk = n.id == m.konum
          ? r.vurgu
          : n.id == hedef
              ? r.hedef
              : etiketli
                  ? const Color(0xFF60A5FA)
                  : r.soluk;
      if (etiketli) {
        c.drawCircle(q, 2.6 * s, cizgi..color = renk..strokeWidth = .5 * s);
        c.drawCircle(q, 1.6 * s, dolgu..color = renk);
        _yazi(c, 'N', q, 1.5 * s, r.bg, kalin: true);
      } else {
        c.drawCircle(q, (n.id == m.konum ? 1.6 : .8) * s, dolgu..color = renk);
      }
    }

    // Kullanıcının baktığı yön
    if (m.konum != null && m.yon != null) {
      final n = m.noktalar[m.konum]!;
      final q = _p(n.x, n.y);
      c.save();
      c.translate(q.dx, q.dy);
      c.rotate(m.yon! * math.pi / 180);
      final ok = Path()
        ..moveTo(0, -5.2 * s)
        ..lineTo(1.8 * s, -2.4 * s)
        ..lineTo(-1.8 * s, -2.4 * s)
        ..close();
      c.drawPath(ok, dolgu..color = r.vurgu);
      c.restore();
    }

    // Girişler
    final gi = m.noktalar['GIRIS'];
    if (gi != null) _yazi(c, en ? '◀ ENTRANCE' : '◀ ANA GİRİŞ', _p(gi.x + 9, gi.y), 2.4 * s, r.acil, kalin: true);
    final ag = m.noktalar['AVLU_GIRIS'];
    if (ag != null) _yazi(c, en ? '▲ COURTYARD ENTRANCE' : '▲ AVLU GİRİŞİ', _p(ag.x, ag.y - 4), 2.2 * s, r.acil, kalin: true);
  }

  @override
  bool shouldRepaint(covariant _PlanCizici o) => true;
}
