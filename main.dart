// İKÇÜ Yol Rehberi — Görme engelli öğrenciler için NFC etiketli fakülte içi navigasyon
import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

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
      title: 'İKÇÜ Yol Rehberi',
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
  String mesaj = 'Uygulama hazırlanıyor...';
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
            ? 'Telefonun NFC okuyucusu hazır. Etiket okumak için ETİKET OKUT düğmesine dokunun, sonra telefonun üst kısmını etikete yaklaştırın.'
            : 'Telefonun NFC okuyucusu hazır. Telefonun arka yüzünü bulunduğunuz yerdeki etikete yaklaştırın.',
            titresim: 'varis');
      }
    } else if (sesli) {
      await _soyle(
          'Telefonun NFC özelliği kapalı ya da yok. Telefon ayarlarından NFC\'yi açıp ETİKET OKUT düğmesine dokunun.',
          titresim: 'uyari');
    }
  }

  Future<void> _hazirla() async {
    final json = await rootBundle.loadString('assets/harita.json');
    motor = NavMotoru(jsonDecode(json));
    await ses.baslat();
    if (!ses.sttHazir) {
      await _soyle('Uyarı: Ses tanıma kullanılamıyor. Mikrofon iznini ve Google ses hizmetlerini kontrol edin.');
    }
    // Uygulama bir etikete dokunulunca açıldıysa (Android) tanıtımı atla, doğrudan konumu söyle
    final baslangicEtiketi = await _baslangicEtiketiAl();
    if (baslangicEtiketi != null) {
      await _nfcBaslat(sesli: false);
      await _etiketGeldi(baslangicEtiketi);
      return;
    }
    await _soyle('İKÇÜ Yol Rehberi açıldı.');
    await _nfcBaslat();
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
      await _soyle('Ses tanıma kullanılamıyor.', titresim: 'uyari');
      return;
    }
    HapticFeedback.mediumImpact();
    setState(() {
      dinliyor = true;
      mesaj = 'Dinliyorum...';
    });
    final metin = await ses.dinle();
    if (!mounted) return;
    setState(() => dinliyor = false);
    if (metin.trim().isEmpty) {
      final h = ses.sonHata;
      final neden = h.contains('permission')
          ? ' Mikrofon izni kapalı görünüyor, telefon ayarlarından izin verin.'
          : (h.contains('network') || h.contains('server'))
              ? ' Ses tanıma için internet bağlantısı gerekiyor.'
              : h.contains('busy')
                  ? ' Ses tanıma meşgul, birkaç saniye sonra tekrar deneyin.'
                  : ' Telefonu ağzınıza biraz daha yaklaştırıp tekrar deneyin.';
      await _soyle('Sizi duyamadım.$neden', titresim: 'uyari');
      return;
    }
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
    ses.konus('$ad düğmesi. $aciklama Çalıştırmak için tekrar dokunun.');
    _hazirZaman = Timer(const Duration(seconds: 6), () {
      if (mounted) setState(() => _hazirDugme = null);
    });
  }

  // ---- Arayüz ----
  String get _nfcYazi => switch (nfcDurum) {
        NfcDurum.okuyor => 'Telefon NFC dinliyor',
        NfcDurum.hazir => 'Telefon NFC hazır',
        NfcDurum.kapali => 'Telefon NFC kapalı veya yok',
        NfcDurum.yok => 'Telefon NFC kontrol ediliyor',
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
    final konumAd = m?.konum != null ? m!.noktalar[m.konum]!.ad : 'Bilinmiyor';
    final hedefId = m?.hedef ?? m?.bekleyenHedef;
    final hedefAd = hedefId != null ? m!.noktalar[hedefId]!.ad : '—';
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
              child: Text('İ', style: TextStyle(color: r.vurguYazi, fontWeight: FontWeight.w900, fontSize: 18)),
            ),
            const SizedBox(width: 10),
            Text('İKÇÜ Yol Rehberi', style: TextStyle(color: r.yazi, fontWeight: FontWeight.w700, fontSize: 19)),
          ],
        ),
        actions: [
          // Telefon NFC durumu (iOS'ta dokununca okuma başlar)
          Semantics(
            label: '$_nfcYazi. ${nfc.iosMu ? 'Etiket okumak için dokunun.' : 'Durumu duymak için dokunun.'}',
            button: true,
            excludeSemantics: true,
            child: IconButton(
              iconSize: 30,
              icon: Icon(Icons.nfc, color: nfcKullanilabilir ? r.hedef : r.soluk),
              onPressed: () => _dugmeDokun('nfc', 'Telefon NFC', '$_nfcYazi.', () async {
                if (!nfcKullanilabilir) {
                  await _nfcBaslat();
                } else if (nfc.iosMu) {
                  await nfc.tekOkuma();
                } else {
                  await _soyle('Telefonun NFC okuyucusu açık. Telefonun arka yüzünü etikete yaklaştırın.');
                }
              }),
            ),
          ),
          Semantics(
            label: 'Kat planı',
            button: true,
            excludeSemantics: true,
            child: IconButton(
              iconSize: 28,
              icon: Icon(Icons.map_outlined, color: r.vurgu),
              onPressed: _planAc,
            ),
          ),
          Semantics(
            label: 'Ayarlar ve test paneli',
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
                          child: Text('Konum: $konumAd',
                              overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 14, color: r.soluk)),
                        ),
                        Text(kalan > 0 ? '$kalan etiket kaldı' : _okuyucuYazi,
                            style: TextStyle(fontSize: 14, color: r.soluk)),
                      ],
                    ),
                    Text('Hedef: $hedefAd',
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
                  Expanded(child: _kucukDugme('tekrar', 'TEKRAR', Icons.replay, 'Tekrar', 'Son talimatı tekrar dinlersiniz.', () {
                    _soyle(motor?.sonMesaj.isNotEmpty == true ? motor!.sonMesaj : 'Henüz bir talimat yok.');
                  })),
                  const SizedBox(width: 10),
                  Expanded(child: _kucukDugme('nerede', 'NEREDEYİM', Icons.place, 'Neredeyim', 'Bulunduğunuz yeri söyler.', () {
                    if (motor != null) _isle(motor!.komut('neredeyim'));
                  })),
                ]),
              ),
              const SizedBox(height: 10),
              SizedBox(
                height: 92,
                child: Row(children: [
                  Expanded(child: _kucukDugme('cevre', 'ÇEVREM', Icons.radar, 'Çevrem', 'Etrafınızdaki odaları ve yönlerini söyler.', () {
                    if (motor != null) _isle(motor!.cevre());
                  })),
                  const SizedBox(width: 10),
                  Expanded(child: _kucukDugme('acil', 'ACİL ÇIKIŞ', Icons.warning_amber_rounded, 'Acil çıkış', 'Sizi en yakın çıkışa yönlendirir.', () {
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
      label: dinliyor ? 'Dinleniyor. Durdurmak için dokunun.' : 'Konuş. Gitmek istediğiniz yeri söylemek için dokunun.',
      excludeSemantics: true,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(26),
          onTap: dinliyor
              ? ses.dinlemeyiDurdur
              : () => _dugmeDokun('konus', 'Konuş', 'Gitmek istediğiniz yeri söylersiniz.', () => _dinleVeIsle()),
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
                  if (hazir) _rozet('TEKRAR DOKUN', r.vurguYazi, r.vurgu2),
                  Icon(dinliyor ? Icons.hearing : Icons.mic, size: 72, color: dinliyor ? Colors.white : r.vurguYazi),
                  const SizedBox(height: 4),
                  Text(dinliyor ? 'DİNLİYOR' : 'KONUŞ',
                      style: TextStyle(
                          fontSize: 30,
                          fontWeight: FontWeight.w900,
                          letterSpacing: 1,
                          color: dinliyor ? Colors.white : r.vurguYazi)),
                  Text(dinliyor ? 'Durdurmak için dokun' : 'Gideceğin yeri söyle',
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
      ses.konus('Durdur düğmesi. Konuşmayı susturur. Şu an aktif rota yok.');
      return;
    }
    _dugmeDokun('durdur', 'Durdur', 'Navigasyonu bitirir.', () {
      _rotaBaslangic = 0;
      _isle(m.komut('iptal'));
    });
  }

  Widget _durdurDugmesi() {
    final hazir = _hazirDugme == 'durdur';
    final rotaVar = motor?.hedef != null;
    return Semantics(
      button: true,
      label: 'Durdur. Konuşmayı hemen susturur. Sessizken navigasyonu bitirir.',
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
            hazir ? _rozet('TEKRAR DOKUN', r.yazi, r.panel) : Icon(Icons.stop_rounded, size: 34, color: r.yazi),
            const SizedBox(width: 10),
            Text(rotaVar ? 'DURDUR / BİTİR' : 'DURDUR',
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
      label: 'Etiket okut. $_nfcYazi. Telefonun arka yüzünü duvardaki etikete yaklaştırın.',
      excludeSemantics: true,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(26),
          onTap: () => _dugmeDokun('nfc_buyuk', 'Etiket okut',
              nfc.iosMu ? 'Okumayı başlatır.' : 'Telefonun arka yüzünü etikete yaklaştırın.', () async {
            if (!acik) {
              await _nfcBaslat();
            } else if (nfc.iosMu) {
              await nfc.tekOkuma();
            } else {
              await nfc.devam();
              await _soyle('Okumaya hazırım. Telefonun arka yüzünü duvardaki etikete yaklaştırın.');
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
                  if (hazir) _rozet('TEKRAR DOKUN', r.yazi, r.panel),
                  Icon(Icons.nfc, size: 72, color: c),
                  const SizedBox(height: 4),
                  Text('ETİKET\nOKUT',
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 26, height: 1.05, fontWeight: FontWeight.w900, color: r.yazi)),
                  const SizedBox(height: 4),
                  Text(
                      !acik
                          ? 'NFC kapalı'
                          : okuyor
                              ? 'Dinliyor'
                              : (nfc.iosMu ? 'Dokun ve yaklaştır' : 'Hazır'),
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
            hazir ? _rozet('TEKRAR DOKUN', r.yazi, r.panel) : Icon(ikon, size: 30, color: c),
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
      builder: (_) => PlanSayfasi(motor: m, r: r, etiketOkut: (id) => _etiketGeldi('ID:$id')),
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
              Text('Ayarlar', style: TextStyle(color: r.vurgu, fontSize: 20, fontWeight: FontWeight.w700)),
              const SizedBox(height: 8),
              TextField(
                decoration: const InputDecoration(
                  labelText: 'Komutu yazarak dene (ör. hz 72, evet, çevrem)',
                  border: OutlineInputBorder(),
                ),
                textInputAction: TextInputAction.send,
                onSubmitted: (t) {
                  if (t.trim().isEmpty) return;
                  Navigator.pop(ctx);
                  _isle(m.komut(t));
                },
              ),
              const SizedBox(height: 8),
              Text('Konuşma hızı', style: TextStyle(color: r.yazi, fontSize: 16)),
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
                    ? 'Etiketler telefonla doğrudan okunur.'
                    : 'Telefon ayarlarından NFC\'yi açıp "Yeniden dene"ye dokunun.'),
                trailing: nfcKullanilabilir
                    ? null
                    : TextButton(
                        onPressed: () async {
                          Navigator.pop(ctx);
                          await _nfcBaslat();
                        },
                        child: const Text('Yeniden dene'),
                      ),
              ),
              SwitchListTile(
                title: const Text('Açık tema'),
                subtitle: const Text('Az gören kullanıcılar için açık zemin'),
                value: widget.acikTema,
                onChanged: (v) {
                  widget.temaDegistir(v);
                  Navigator.pop(ctx);
                },
              ),
              SwitchListTile(
                title: const Text('Önce düğme adını söyle'),
                subtitle: const Text('İlk dokunuş okur, ikinci dokunuş çalıştırır (TalkBack açıkken otomatik kapanır)'),
                value: onceSoyle,
                onChanged: (v) {
                  setState(() => onceSoyle = v);
                  setSheet(() {});
                },
              ),
              SwitchListTile(
                title: const Text('Hedefi onaylat'),
                subtitle: const Text('"Hedef: ... Onaylıyor musunuz?" sorusu'),
                value: m.onayIste,
                onChanged: (v) {
                  setState(() => m.onayIste = v);
                  setSheet(() {});
                },
              ),
              Divider(color: r.cizgi),
              Text('Etiket simülasyonu (okuyucu olmadan test)',
                  style: TextStyle(color: r.vurgu, fontSize: 18, fontWeight: FontWeight.w700)),
              for (final k in m.katlar) ...[
                Padding(
                  padding: const EdgeInsets.only(top: 12, bottom: 4),
                  child: Text(k['ad'] as String,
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
                    title: Text(n.ad, style: const TextStyle(fontSize: 17)),
                    subtitle: Text('Etikete yazılacak: …/?e=${n.id}'),
                    onTap: () {
                      Navigator.pop(ctx);
                      _etiketGeldi('ID:${n.id}');
                    },
                  ),
              ],
              Divider(color: r.cizgi),
              ListTile(
                leading: Icon(Icons.restart_alt, color: r.acil),
                title: const Text('Navigasyonu sıfırla'),
                onTap: () {
                  Navigator.pop(ctx);
                  m.sifirla();
                  _rotaBaslangic = 0;
                  _soyle('Sıfırlandı. Bulunduğunuz yerdeki etiketi okutun.');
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
  const PlanSayfasi({super.key, required this.motor, required this.r, required this.etiketOkut});
  @override
  State<PlanSayfasi> createState() => _PlanSayfasiState();
}

class _PlanSayfasiState extends State<PlanSayfasi> {
  // Çizim alanı (metre): bina merkezi = iç avlunun ortası
  static const double vx = -66, vy = -71, vw = 140, vh = 70;

  @override
  Widget build(BuildContext context) {
    final r = widget.r, m = widget.motor;
    final konum = m.konum != null ? m.noktalar[m.konum]!.ad : 'Bilinmiyor';
    final hedefId = m.hedef ?? m.bekleyenHedef;
    return Scaffold(
      appBar: AppBar(
        backgroundColor: r.panel2,
        title: Text('Zemin kat planı', style: TextStyle(color: r.yazi, fontWeight: FontWeight.w700)),
        iconTheme: IconThemeData(color: r.vurgu),
      ),
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
              child: Text('Konum: $konum\nHedef: ${hedefId != null ? m.noktalar[hedefId]!.ad : '—'}',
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
                        painter: _PlanCizici(m, r, olcek),
                      ),
                    ),
                  ),
                );
              }),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
              child: Wrap(spacing: 14, runSpacing: 6, children: [
                _lejant(r.vurgu, 'Siz'),
                _lejant(r.hedef, 'Hedef'),
                _lejant(const Color(0xFF60A5FA), 'NFC etiketi (dokun = okut)'),
                _lejant(r.soluk, 'Etiketsiz ara nokta'),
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
  _PlanCizici(this.m, this.r, this.s);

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
    _yazi(c, 'İÇ AVLU', _p(0, 18), 3.0 * s, r.soluk);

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
      _yazi(c, o['ad'] as String, _kutup(am, rm), ((a2 - a1) < 9 ? 1.7 : 2.4) * s, hd ? r.hedef : r.yazi,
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
    if (gi != null) _yazi(c, '◀ ANA GİRİŞ', _p(gi.x + 9, gi.y), 2.4 * s, r.acil, kalin: true);
    final ag = m.noktalar['AVLU_GIRIS'];
    if (ag != null) _yazi(c, '▲ AVLU GİRİŞİ', _p(ag.x, ag.y - 4), 2.2 * s, r.acil, kalin: true);
  }

  @override
  bool shouldRepaint(covariant _PlanCizici o) => true;
}
