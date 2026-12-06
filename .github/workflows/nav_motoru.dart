// PATHLY rota ve talimat motoru — Türkçe / English.
// Harita, Dijkstra, dönüş/kapı tarafı, sesli komut eşleme, oda numarası, acil çıkış, "çevremde ne var".
import 'dart:math' as math;

String normalizeTr(String s) {
  var t = s
      .replaceAll('I', 'ı')
      .replaceAll('İ', 'i')
      .toLowerCase()
      .replaceAll('ç', 'c')
      .replaceAll('ğ', 'g')
      .replaceAll('ı', 'i')
      .replaceAll('ö', 'o')
      .replaceAll('ş', 's')
      .replaceAll('ü', 'u')
      .replaceAll('â', 'a')
      .replaceAll('î', 'i')
      .replaceAll('û', 'u');
  t = t.replaceAll(RegExp(r'[^a-z0-9]+'), ' ').trim();
  return t;
}

String uidNorm(String s) => s.toUpperCase().replaceAll(RegExp(r'[^0-9A-F]'), '');

String _buyukHarf(String s) {
  if (s.isEmpty) return s;
  final ilk = s[0] == 'i' ? 'İ' : s[0].toUpperCase();
  return ilk + s.substring(1);
}

String _kucukHarfTr(String s) => s.replaceAll('I', 'ı').replaceAll('İ', 'i').toLowerCase();

// ---- Sayılar: "yetmiş ikiye", "seventy two", "72" -> "72" ----
const _onlar = {
  'yirmi': 20, 'otuz': 30, 'kirk': 40, 'elli': 50, 'altmis': 60, 'yetmis': 70, 'seksen': 80, 'doksan': 90,
  'twenty': 20, 'thirty': 30, 'forty': 40, 'fifty': 50, 'sixty': 60, 'seventy': 70, 'eighty': 80, 'ninety': 90,
};
const _birler = {
  'bir': 1, 'iki': 2, 'uc': 3, 'dort': 4, 'bes': 5, 'alti': 6, 'yedi': 7, 'sekiz': 8, 'dokuz': 9,
  'one': 1, 'two': 2, 'three': 3, 'four': 4, 'five': 5, 'six': 6, 'seven': 7, 'eight': 8, 'nine': 9,
};

int? _onlarDegeri(String w) {
  if (w == 'on' || w == 'ona' || w == 'onu' || w == 'ten') return 10;
  for (final e in _onlar.entries) {
    if (w.startsWith(e.key)) return e.value;
  }
  return null;
}

int? _birlerDegeri(String? w) {
  if (w == null) return null;
  for (final e in _birler.entries) {
    if (w.startsWith(e.key)) return e.value;
  }
  return null;
}

List<String> sayilariBul(String n) {
  final out = RegExp(r'\d+').allMatches(n).map((m) => m.group(0)!).toList();
  final k = n.split(' ');
  for (var i = 0; i < k.length; i++) {
    final o = _onlarDegeri(k[i]);
    if (o != null) {
      var v = o;
      final b = _birlerDegeri(i + 1 < k.length ? k[i + 1] : null);
      if (b != null) {
        v += b;
        i++;
      }
      out.add('$v');
    }
  }
  return out;
}

class Nokta {
  final String id, ad, adEn, tip, etiket, not, notEn, konumMetni, konumMetniEn;
  final double x, y;
  final int kat;
  final double? cikisYonu, kapiYonu, girisYonu;
  final bool cikis, nfc;
  final List<String> anahtar, numaralar;
  Nokta.fromJson(Map<String, dynamic> j)
      : id = j['id'],
        ad = j['ad'],
        adEn = j['ad_en'] ?? j['ad'],
        tip = j['tip'] ?? 'kontrol',
        etiket = j['etiket'] ?? '',
        not = j['not'] ?? '',
        notEn = j['not_en'] ?? '',
        konumMetni = j['konumMetni'] ?? 'Konumunuz: ${j['ad']}.',
        konumMetniEn = j['konumMetni_en'] ?? 'You are at: ${j['ad_en'] ?? j['ad']}.',
        x = (j['x'] as num).toDouble(),
        y = (j['y'] as num).toDouble(),
        kat = (j['kat'] ?? 0) as int,
        cikisYonu = j['cikisYonu'] == null ? null : (j['cikisYonu'] as num).toDouble(),
        kapiYonu = j['kapiYonu'] == null ? null : (j['kapiYonu'] as num).toDouble(),
        girisYonu = j['girisYonu'] == null ? null : (j['girisYonu'] as num).toDouble(),
        cikis = j['cikis'] == true,
        nfc = j['nfc'] == true,
        anahtar = [...List<String>.from(j['anahtar'] ?? []), ...List<String>.from(j['anahtar_en'] ?? [])],
        numaralar = List<String>.from(j['numaralar'] ?? []);
}

class Kenar {
  final String to, tarif, tarifEn, uyari, uyariEn, tip;
  final double d;
  final bool dikey; // asansör / merdiven (katlar arası)
  Kenar(this.to, this.d, this.tarif, this.tarifEn, this.uyari, this.uyariEn, this.tip)
      : dikey = tip == 'asansor' || tip == 'merdiven';
}

class Sonuc {
  final String mesaj;
  final String? titresim; // kisa, sag, sol, uyari, varis
  final bool dinle; // cevap bekleniyor mu (mikrofon otomatik açılsın)
  Sonuc(this.mesaj, {this.titresim, this.dinle = false});
}

class NavMotoru {
  final Map<String, dynamic> harita;
  bool onayIste;
  String dil; // 'tr' | 'en'
  final Map<String, Nokta> noktalar = {};
  final List<Nokta> sirali = [];
  final Map<String, String> etiketten = {};
  final Map<String, List<Kenar>> komsu = {};
  final List<Map<String, dynamic>> katlar = [];
  late final double baslangicYonu;

  String? konum;
  double? yon;
  String? hedef;
  List<String> rota = [];
  String? bekleyenOnay;
  String? bekleyenHedef;
  bool acilMod = false;
  String sonMesaj = '';

  static const _evet = ['evet', 'tamam', 'onayla', 'onayliyorum', 'dogru', 'olur', 'aynen',
      'yes', 'yeah', 'yep', 'okay', 'ok', 'sure', 'correct', 'confirm'];
  static const _hayir = ['hayir', 'yanlis', 'degil', 'vazgec', 'no', 'nope', 'wrong'];
  static const _acil = ['acil', 'yangin', 'deprem', 'kacis', 'tahliye', 'imdat',
      'emergency', 'fire', 'earthquake', 'evacuate', 'evacuation'];
  static const _cikisK = ['cikis', 'cikmak', 'disari', 'cik', 'exit', 'outside', 'leave'];
  static const _iptal = ['iptal', 'dur', 'bitir', 'cancel', 'stop'];
  static const _liste = ['hedefler', 'liste', 'yardim', 'destinations', 'places', 'list', 'help'];

  NavMotoru(this.harita, {this.onayIste = true, this.dil = 'tr'}) {
    baslangicYonu = ((harita['baslangicYonu'] ?? 0) as num).toDouble();
    for (final k in (harita['katlar'] as List? ??
        [
          {'no': 0, 'ad': 'Zemin Kat', 'ad_en': 'Ground Floor'}
        ])) {
      katlar.add(Map<String, dynamic>.from(k));
    }
    for (final j in harita['noktalar'] as List) {
      final n = Nokta.fromJson(Map<String, dynamic>.from(j));
      noktalar[n.id] = n;
      sirali.add(n);
      komsu[n.id] = [];
      if (n.etiket.isNotEmpty) etiketten[uidNorm(n.etiket)] = n.id;
    }
    for (final j in harita['yollar'] as List) {
      final a = j['a'] as String, b = j['b'] as String;
      final d = j['mesafe'] != null ? (j['mesafe'] as num).toDouble() : mesafe(a, b);
      final tip = (j['tip'] ?? 'koridor') as String;
      final tarif = (j['tarif'] ?? '') as String;
      final tarifEn = (j['tarif_en'] ?? tarif) as String;
      final tarifG = (j['tarifGeri'] ?? tarif) as String;
      final tarifGEn = (j['tarifGeri_en'] ?? j['tarif_en'] ?? tarifG) as String;
      final uyari = (j['uyari'] ?? '') as String;
      final uyariEn = (j['uyari_en'] ?? uyari) as String;
      final uyariG = (j['uyariGeri'] ?? uyari) as String;
      final uyariGEn = (j['uyariGeri_en'] ?? j['uyari_en'] ?? uyariG) as String;
      komsu[a]!.add(Kenar(b, d, tarif, tarifEn, uyari, uyariEn, tip));
      komsu[b]!.add(Kenar(a, d, tarifG, tarifGEn, uyariG, uyariGEn, tip));
    }
  }

  // ---- Dil ----
  bool get en => dil == 'en';
  String L(String tr, String enMetin) => en ? enMetin : tr;
  String ad(String id) => en ? noktalar[id]!.adEn : noktalar[id]!.ad;
  /// Cümle içinde doğal İngilizce: "the west stairs", "classroom HZ-72", "the foyer (HZ-82)"
  String adC(String id) {
    if (!en) return ad(id);
    final a = ad(id);
    if (RegExp(r'^(Room|Classroom) ').hasMatch(a)) return a[0].toLowerCase() + a.substring(1);
    if (a.startsWith('HZ-')) return a;
    return 'the ${a.split(' ').map((w) => RegExp(r'\d|^[A-Z]{2,}|^\(').hasMatch(w) ? w : w.toLowerCase()).join(' ')}';
  }

  String kisaAd(String id) => ad(id).replaceAll(RegExp(r' \(.*\)$'), '');
  String notu(Nokta n) => en ? n.notEn : n.not;
  String konumCumlesi(String id) => en ? noktalar[id]!.konumMetniEn : noktalar[id]!.konumMetni;
  String tarifi(Kenar k) => en ? k.tarifEn : k.tarif;
  String uyarisi(Kenar k) => en ? k.uyariEn : k.uyari;
  String etiketSay(int k) => en ? '$k ${k == 1 ? 'tag' : 'tags'}' : '$k etiket';

  String katAdi(int no) {
    for (final k in katlar) {
      if (k['no'] == no) return en ? ((k['ad_en'] ?? k['ad']) as String) : k['ad'] as String;
    }
    return en ? (no == 0 ? 'Ground Floor' : 'Floor $no') : (no == 0 ? 'Zemin Kat' : '$no. Kat');
  }

  String kapiAdi(Nokta n) {
    if (en) return n.tip == 'merdiven' ? 'The stairs are' : (n.tip == 'asansor' ? 'The elevator is' : 'The door is');
    return n.tip == 'merdiven' ? 'Merdiven' : (n.tip == 'asansor' ? 'Asansör' : 'Kapı');
  }

  String tarafSozu(String don) => en
      ? switch (don) { 'sag' => 'on your right', 'sol' => 'on your left', 'duz' => 'straight ahead', _ => 'behind you' }
      : switch (don) { 'sag' => 'sağ tarafınızda', 'sol' => 'sol tarafınızda', 'duz' => 'tam karşınızda', _ => 'arkanızda' };

  String _kapiCumlesi(Nokta n, double? y) {
    if (n.kapiYonu == null || y == null) return '';
    return ' ${kapiAdi(n)} ${tarafSozu(donus(y, n.kapiYonu!))}.';
  }

  void sifirla() {
    konum = null;
    yon = null;
    hedef = null;
    rota = [];
    bekleyenOnay = null;
    bekleyenHedef = null;
    acilMod = false;
    sonMesaj = '';
  }

  int get kalanNokta => hedef == null ? 0 : math.max(1, rota.skip(1).where(etiketli).length);

  // ---- Etiket ----
  bool etiketli(String id) {
    final n = noktalar[id];
    return n != null && (n.nfc || n.etiket.isNotEmpty);
  }

  /// "ID:HZ72", "https://site/?e=HZ72" (etikete yazılı bağlantı) veya UID
  String? etiketCoz(String ham) {
    final s = ham.trim();
    var m = RegExp(r'^ID:(.+)$', caseSensitive: false).firstMatch(s);
    if (m != null && noktalar.containsKey(m.group(1))) return m.group(1);
    m = RegExp(r'[?&#]e=([A-Za-z0-9_]+)').firstMatch(s);
    if (m != null && noktalar.containsKey(m.group(1)!.toUpperCase())) return m.group(1)!.toUpperCase();
    return etiketten[uidNorm(s)];
  }

  // ---- Geometri ----
  double mesafe(String a, String b) {
    final A = noktalar[a]!, B = noktalar[b]!;
    return math.sqrt(math.pow(B.x - A.x, 2) + math.pow(B.y - A.y, 2));
  }

  /// 0 = krokide yukarı, 90 = sağ
  double yonAcisi(String a, String b) {
    final A = noktalar[a]!, B = noktalar[b]!;
    return (math.atan2(B.x - A.x, B.y - A.y) * 180 / math.pi + 360) % 360;
  }

  Kenar? kenar(String a, String b) {
    for (final k in komsu[a] ?? <Kenar>[]) {
      if (k.to == b) return k;
    }
    return null;
  }

  double? varisYonu(String a, String b) {
    final k = kenar(a, b);
    if (k != null && k.dikey) return noktalar[b]!.cikisYonu;
    return yonAcisi(a, b);
  }

  double fark(double gelis, double gidis) => ((gidis - gelis + 540) % 360) - 180;

  String donus(double gelis, double gidis) {
    final f = fark(gelis, gidis);
    if (f.abs() <= 35) return 'duz';
    if (f.abs() >= 145) return 'geri';
    return f > 0 ? 'sag' : 'sol';
  }

  // ---- Rota ----
  (Map<String, double>, Map<String, String>) dijkstraTum(String bas) {
    final dist = <String, double>{};
    final prev = <String, String>{};
    final q = noktalar.keys.toSet();
    for (final k in q) {
      dist[k] = double.infinity;
    }
    dist[bas] = 0;
    while (q.isNotEmpty) {
      String? u;
      for (final k in q) {
        if (u == null || dist[k]! < dist[u]!) u = k;
      }
      if (u == null || dist[u] == double.infinity) break;
      q.remove(u);
      for (final e in komsu[u]!) {
        final alt = dist[u]! + e.d;
        if (alt < dist[e.to]!) {
          dist[e.to] = alt;
          prev[e.to] = u;
        }
      }
    }
    return (dist, prev);
  }

  List<String> dijkstra(String bas, String son) {
    final (dist, prev) = dijkstraTum(bas);
    if (dist[son] == double.infinity) return [];
    final yol = <String>[son];
    while (yol.first != bas) {
      yol.insert(0, prev[yol.first]!);
    }
    return yol;
  }

  String? enYakin(List<String> adaylar) {
    if (adaylar.isEmpty) return null;
    if (adaylar.length == 1 || konum == null) return adaylar.first;
    final (dist, _) = dijkstraTum(konum!);
    final l = [...adaylar]..sort((a, b) => dist[a]!.compareTo(dist[b]!));
    return l.first;
  }

  /// Yürüme mesafesi (asansör/merdiven hariç)
  double rotaUzunlugu(List<String> r) {
    double t = 0;
    for (var i = 1; i < r.length; i++) {
      final k = kenar(r[i - 1], r[i])!;
      if (!k.dikey) t += k.d;
    }
    return t;
  }

  int _sonrakiEtiketIndeksi() {
    for (var i = 1; i < rota.length; i++) {
      if (etiketli(rota[i])) return i;
    }
    return rota.length - 1;
  }

  /// Bulunulan yerden bir sonraki ETİKETE kadar olan yolu tek talimatta anlatır.
  Sonuc _adimTalimati() {
    final j = _sonrakiEtiketIndeksi();
    final parcalar = <String>[];
    final uyarilar = <String>[];
    double? y = yon;
    String? ilkTit;
    String? gDon;
    String gTarif = '';
    double gD = 0, gKavis = 0;
    bool grupVar = false;

    String titOf(String? d) => switch (d) { 'sag' => 'sag', 'sol' => 'sol', 'geri' => 'uyari', _ => 'kisa' };

    void yaz() {
      if (!grupVar) return;
      final adim = math.max(1, (gD / 0.7).round());
      final ilk = parcalar.isEmpty;
      String t;
      if (en) {
        final donSoz = switch (gDon) {
          'sag' => 'turn right and walk ',
          'sol' => 'turn left and walk ',
          'geri' => 'turn around and walk ',
          _ => null,
        };
        final govde = donSoz != null ? '$donSoz$gTarif' : '${gDon == 'duz' ? 'walk straight ' : 'walk '}$gTarif';
        t = '${ilk ? _buyukHarf(govde) : 'Then $govde'}, about $adim steps.';
        if (gKavis.abs() >= 15) t += ' The corridor curves to the ${gKavis > 0 ? 'right' : 'left'} along the way.';
      } else {
        final donSoz = switch (gDon) {
          'sag' => 'sağa dönün, ',
          'sol' => 'sola dönün, ',
          'geri' => 'arkanızı dönün, ',
          _ => null,
        };
        if (donSoz != null) {
          t = '${ilk ? _buyukHarf(donSoz) : 'Sonra $donSoz'}$gTarif ilerleyin';
        } else {
          t = '${ilk ? _buyukHarf(gTarif) : 'Sonra $gTarif'}${gDon == 'duz' ? ' düz' : ''} ilerleyin';
        }
        t += ', yaklaşık $adim adım.';
        if (gKavis.abs() >= 15) t += ' Koridor bu arada ${gKavis > 0 ? 'sağa' : 'sola'} doğru kıvrılıyor.';
      }
      parcalar.add(t);
      grupVar = false;
    }

    for (var i = 0; i < j; i++) {
      final a = rota[i], b = rota[i + 1];
      final k = kenar(a, b)!;
      final uy = uyarisi(k);
      if (uy.isNotEmpty && !uyarilar.contains(uy)) uyarilar.add(uy);
      if (k.dikey) {
        yaz();
        parcalar.add('${tarifi(k)}.');
        ilkTit ??= 'uyari';
        y = varisYonu(a, b);
        continue;
      }
      final h = yonAcisi(a, b);
      final don = y == null ? null : donus(y, h);
      final f = y == null ? 0.0 : fark(y, h);
      if (grupVar && don == 'duz') {
        gD += k.d;
        gKavis += f;
      } else {
        yaz();
        grupVar = true;
        gDon = don;
        gTarif = tarifi(k);
        gD = k.d;
        gKavis = 0;
        ilkTit ??= titOf(don);
      }
      y = h;
    }
    yaz();

    final hedefN = noktalar[rota[j]]!;
    final hAd = ad(hedefN.id);
    var s = parcalar.join(' ');
    if (etiketli(hedefN.id)) {
      s += hedefN.id == hedef
          ? L(' $hAd kapısındaki etiketi okutun.', ' Scan the tag at the door of ${adC(hedefN.id)}.')
          : L(' Ardından $hAd etiketini okutun.', ' Then scan the tag at ${adC(hedefN.id)}.');
    } else {
      s += L(' Böylece $hAd önüne ulaşacaksınız.', ' You will then reach ${adC(hedefN.id)}.');
      s += _kapiCumlesi(hedefN, y);
      final nt = notu(hedefN);
      if (nt.isNotEmpty) s += ' $nt';
    }
    if (uyarilar.isNotEmpty) s += '${L(' Dikkat: ', ' Caution: ')}${uyarilar.join(' ')}';
    final kalanEt = rota.skip(1).where(etiketli).length;
    if (kalanEt > 1) s += L(' Hedefe kadar $kalanEt etiket var.', ' $kalanEt tags left on this route.');
    return Sonuc(s, titresim: ilkTit ?? 'kisa');
  }

  Sonuc _sonuc(String mesaj, {String? titresim, bool dinle = false}) {
    sonMesaj = mesaj;
    return Sonuc(mesaj, titresim: titresim, dinle: dinle);
  }

  Sonuc _rotaBaslat(String hedefId, {String? onEk}) {
    bekleyenHedef = null;
    final hn = noktalar[hedefId]!;
    final hAd = ad(hedefId);
    if (konum == null) {
      bekleyenHedef = hedefId;
      return _sonuc(L('Hedef kaydedildi: $hAd. Bulunduğunuz yerdeki etiketi okutun.', 'Destination saved: $hAd. Scan the tag where you are.'),
          titresim: 'kisa');
    }
    hedef = hedefId;
    if (konum == hedefId) {
      hedef = null;
      acilMod = false;
      return _sonuc(L('Zaten $hAd noktasındasınız.', 'You are already at ${adC(hedefId)}.'), titresim: 'varis');
    }
    rota = dijkstra(konum!, hedefId);
    if (rota.isEmpty) {
      hedef = null;
      return _sonuc(L('Bu hedefe rota bulunamadı.', 'No route was found to this destination.'), titresim: 'uyari');
    }
    var m = (rotaUzunlugu(rota) / 5).round() * 5;
    if (m == 0) m = 5;
    final katBilgi = hn.kat != noktalar[konum]!.kat
        ? L(' Hedef ${_kucukHarfTr(katAdi(hn.kat))}ta.', ' The destination is on the ${katAdi(hn.kat).toLowerCase()}.')
        : '';
    final t = _adimTalimati();
    final bas = onEk ?? L('Rota hesaplandı. ', 'Route calculated. ');
    return _sonuc('$bas$hAd${L(', yaklaşık $m metre.', ', about $m meters.')}$katBilgi ${t.mesaj}', titresim: t.titresim);
  }

  String _varisMesaji(Nokta n) {
    var s = '${L('Hedefinize ulaştınız. ', 'You have arrived at your destination. ')}${ad(n.id)}.';
    s += _kapiCumlesi(n, yon);
    final nt = notu(n);
    if (nt.isNotEmpty) s += ' $nt';
    return s;
  }

  /// NFC'den gelen etiket (UID, bağlantı ya da "ID:...")
  Sonuc etiketOkundu(String uidHam) {
    final id = etiketCoz(uidHam);
    if (id == null) {
      final baglanti = RegExp(r'://|[?&#]e=|^ID:', caseSensitive: false).hasMatch(uidHam);
      final uid = baglanti ? '' : uidNorm(uidHam);
      return _sonuc(
          uid.isNotEmpty
              ? '${L('Tanımsız etiket. Kimlik: ', 'Unknown tag. ID: ')}${uid.split('').join(' ')}'
              : L('Bu etiket haritada tanımlı değil.', 'This tag is not on the map.'),
          titresim: 'uyari');
    }
    final onceki = konum;
    if (onceki != null && onceki != id) {
      final iRota = rota.indexOf(id);
      if (kenar(onceki, id) != null) {
        yon = varisYonu(onceki, id);
      } else if (iRota > 0) {
        yon = varisYonu(rota[iRota - 1], id);
      } else {
        yon = null;
      }
    } else if (onceki == null) {
      final gn = noktalar[id]!;
      yon = gn.tip == 'giris' ? (gn.girisYonu ?? baslangicYonu) : null;
    }
    konum = id;
    final n = noktalar[id]!;

    if (hedef != null) {
      if (id == hedef) {
        final msg = _varisMesaji(n) + (acilMod ? L(' Binadan çıkışa ulaştınız.', ' You have reached an exit.') : '');
        hedef = null;
        rota = [];
        acilMod = false;
        return _sonuc(msg, titresim: 'varis');
      }
      var onEk = '';
      String? tit;
      final i = rota.indexOf(id);
      if (i >= 0) {
        rota = rota.sublist(i);
      } else {
        rota = dijkstra(id, hedef!);
        onEk = L('Rotadan çıktınız, yeni rota hesaplandı. ', 'You are off route, a new route has been calculated. ');
        tit = 'uyari';
      }
      final t = _adimTalimati();
      return _sonuc('$onEk${konumCumlesi(id)} ${t.mesaj}', titresim: tit ?? t.titresim);
    }
    if (bekleyenHedef != null) {
      final r = _rotaBaslat(bekleyenHedef!);
      return _sonuc('${konumCumlesi(id)} ${r.mesaj}', titresim: r.titresim);
    }
    return _sonuc('${konumCumlesi(id)}${L(' Nereye gitmek istersiniz?', ' Where would you like to go?')}',
        titresim: 'kisa', dinle: true);
  }

  /// 1) oda numarası  2) en uzun anahtar kelime (TR + EN)  3) eşitlikte en yakın
  String? hedefBul(String n) {
    final sayilar = sayilariBul(n);
    if (sayilar.isNotEmpty) {
      final s = sirali.where((p) => p.numaralar.any(sayilar.contains)).map((p) => p.id).toList();
      if (s.isNotEmpty) return enYakin(s);
    }
    var adaylar = <String>[];
    var enUz = 0;
    final aranan = ' $n ';
    for (final p in sirali) {
      for (final a in p.anahtar) {
        final an = normalizeTr(a);
        if (an.isEmpty || !aranan.contains(' $an')) continue;
        if (an.length > enUz) {
          enUz = an.length;
          adaylar = [p.id];
        } else if (an.length == enUz && !adaylar.contains(p.id)) {
          adaylar.add(p.id);
        }
      }
    }
    return enYakin(adaylar);
  }

  String hedefListesi() {
    final parcalar = <String>[];
    for (final k in katlar) {
      final l = sirali.where((p) => p.tip == 'hedef' && p.kat == k['no']).map((p) => kisaAd(p.id)).toList();
      if (l.isNotEmpty) parcalar.add('${en ? (k['ad_en'] ?? k['ad']) : k['ad']}: ${l.join(', ')}');
    }
    return parcalar.join('. ');
  }

  /// En yakın çıkışa rota. acil=true ise acil durum söylemi ve uyarı titreşimi.
  Sonuc cikisRotasi({bool acil = true}) {
    if (konum == null) {
      return _sonuc(
          acil
              ? L('Acil durum. Konumunuz bilinmiyor. En yakın etiketi okutun, size en yakın çıkışı söyleyeceğim. Gerekirse yüksek sesle yardım isteyin.',
                  'Emergency. Your location is unknown. Scan the nearest tag and I will tell you the nearest exit. Call out for help if needed.')
              : L('Konumunuz bilinmiyor. En yakın etiketi okutun.', 'Your location is unknown. Scan the nearest tag.'),
          titresim: 'uyari');
    }
    final c = enYakin(sirali.where((p) => p.cikis).map((p) => p.id).toList());
    if (c == null) return _sonuc(L('Haritada çıkış tanımlı değil.', 'No exit is defined on the map.'), titresim: 'uyari');
    bekleyenOnay = null;
    if (c == konum) {
      final nt = notu(noktalar[c]!);
      return _sonuc(
          '${acil ? L('Acil durum. ', 'Emergency. ') : ''}${L('Bulunduğunuz yer bir çıkış: ', 'You are at an exit, ')}${ad(c)}. $nt'.trim(),
          titresim: 'uyari');
    }
    acilMod = true;
    final r = _rotaBaslat(c,
        onEk: acil
            ? L('Acil çıkış rotası. En yakın çıkış: ', 'Emergency exit route. Nearest exit: ')
            : L('En yakın çıkış: ', 'Nearest exit: '));
    return _sonuc(r.mesaj, titresim: acil ? 'uyari' : r.titresim);
  }

  /// "Çevremde ne var": kapının tarafı + komşu noktalar yön ve adımla
  Sonuc cevre() {
    if (konum == null) {
      return _sonuc(L('Konumunuz henüz bilinmiyor. En yakın etiketi okutun.', 'Your location is not known yet. Scan the nearest tag.'),
          titresim: 'uyari');
    }
    final n = noktalar[konum]!;
    final parca = <String>[konumCumlesi(konum!)];
    if (n.kapiYonu != null && yon != null) {
      final taraf = tarafSozu(donus(yon!, n.kapiYonu!));
      parca.add(en ? 'The door of ${adC(n.id).replaceAll(RegExp(r' \(.*\)$'), '')} is $taraf.' : '${kisaAd(n.id)} kapısı $taraf.');
    }
    final yakin = komsu[konum]!.map((k) {
      final a = ad(k.to);
      final adim = math.max(1, (k.d / 0.7).round());
      if (yon == null || k.dikey) return L('$a, $adim adım', '$a, $adim steps');
      final d = donus(yon!, yonAcisi(konum!, k.to));
      if (en) {
        final yer = switch (d) { 'duz' => 'ahead', 'sag' => 'on your right', 'sol' => 'on your left', _ => 'behind you' };
        return '$a $yer, $adim steps';
      }
      final yer = switch (d) { 'duz' => 'ileride', 'sag' => 'sağda', 'sol' => 'solda', _ => 'arkada' };
      return '$yer $a, $adim adım';
    }).toList();
    parca.add('${L('Yakınınızda: ', 'Nearby: ')}${yakin.join('; ')}.');
    if (hedef != null) {
      parca.add(L('Hedefiniz ${ad(hedef!)}, ${etiketSay(kalanNokta)} kaldı.', 'Your destination is ${ad(hedef!)}, ${etiketSay(kalanNokta)} left.'));
    }
    return _sonuc(parca.join(' '));
  }

  /// Kullanıcının sesli komutu (konuşmadan metne çevrilmiş) — Türkçe veya İngilizce
  Sonuc komut(String metin) {
    final n = normalizeTr(metin);
    final kelimeler = n.split(' ');
    bool varMi(List<String> l) => l.any(kelimeler.contains);
    if (n.isEmpty) return _sonuc(L('Sizi duyamadım. Tekrar deneyin.', "I couldn't hear you. Please try again."), titresim: 'uyari');

    if (varMi(_acil) || n.contains('acil cikis') || n.contains('en yakin cikis') || n.contains('nearest exit')) {
      return cikisRotasi();
    }
    if (varMi(_cikisK) || n.contains('way out')) return cikisRotasi(acil: false);
    if (bekleyenOnay != null) {
      final bek = bekleyenOnay!;
      if (varMi(_evet)) {
        bekleyenOnay = null;
        return _rotaBaslat(bek);
      }
      if (varMi(_hayir) && hedefBul(n) == null) {
        bekleyenOnay = null;
        return _sonuc(L('Tamam. Gitmek istediğiniz yeri tekrar söyleyin.', 'Okay. Please say where you want to go again.'), dinle: true);
      }
      bekleyenOnay = null;
    }
    if (n.contains('neredeyim') || n.contains('konumum') || n.contains('where am i') || n.contains('my location')) {
      if (konum == null) {
        return _sonuc(L('Konumunuz henüz bilinmiyor. En yakın etiketi okutun.', 'Your location is not known yet. Scan the nearest tag.'),
            titresim: 'uyari');
      }
      var m = konumCumlesi(konum!);
      if (hedef != null) {
        m += L(' Hedefiniz: ${ad(hedef!)}, ${etiketSay(kalanNokta)} kaldı.', ' Your destination: ${ad(hedef!)}, ${etiketSay(kalanNokta)} left.');
      }
      return _sonuc(m);
    }
    if (n.contains('yakinimda') || n.contains('cevrem') || n.contains('etrafim') || n.contains('ne var') ||
        n.contains('around me') || n.contains('nearby') || n.contains('near me') || n.contains('surround')) {
      return cevre();
    }
    if (n.contains('tekrar') || n.contains('repeat') || n.contains('again')) {
      return Sonuc(sonMesaj.isEmpty ? L('Henüz bir talimat yok.', 'There are no instructions yet.') : sonMesaj);
    }
    if (varMi(_iptal)) {
      hedef = null;
      rota = [];
      bekleyenHedef = null;
      acilMod = false;
      return _sonuc(L('Navigasyon iptal edildi.', 'Navigation cancelled.'), titresim: 'uyari');
    }
    if (n.contains('nereye gidebilirim') || n.contains('where can i go') || varMi(_liste)) {
      return _sonuc(
          L('Gidebileceğiniz yerler. ${hedefListesi()}. Oda numarasını da söyleyebilirsiniz, örneğin H Z yetmiş iki.',
              'Places you can go. ${hedefListesi()}. You can also say a room number, for example H Z seventy two.'),
          dinle: true);
    }
    final h = hedefBul(n);
    if (h == null) {
      return _sonuc(
          L('Anlayamadım. Örneğin, H Z yetmiş ikiye gitmek istiyorum diyebilirsiniz. Yerleri duymak için hedefler deyin.',
              "Sorry, I didn't understand. For example, say: take me to H Z seventy two. Say destinations to hear the places."),
          titresim: 'uyari',
          dinle: true);
    }
    if (onayIste) {
      bekleyenOnay = h;
      return _sonuc(L('Hedef: ${ad(h)}. Onaylıyor musunuz? Evet veya hayır deyin.', 'Destination: ${ad(h)}. Do you confirm? Say yes or no.'),
          dinle: true);
    }
    return _rotaBaslat(h);
  }
}
