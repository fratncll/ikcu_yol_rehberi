// Rota ve talimat motoru: harita, Dijkstra, dönüş/kapı tarafı hesabı, sesli komut eşleme,
// oda numarasıyla arama, acil çıkış ve "çevremde ne var".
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

const _onlar = {
  'yirmi': 20, 'otuz': 30, 'kirk': 40, 'elli': 50,
  'altmis': 60, 'yetmis': 70, 'seksen': 80, 'doksan': 90,
};
const _birler = {
  'bir': 1, 'iki': 2, 'uc': 3, 'dort': 4, 'bes': 5,
  'alti': 6, 'yedi': 7, 'sekiz': 8, 'dokuz': 9,
};

int? _onlarDegeri(String w) {
  if (w == 'on' || w == 'ona' || w == 'onu') return 10;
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

/// "hz yetmis ikiye", "72", "hz-72" -> ["72"]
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
  final String id, ad, tip, etiket, not, konumMetni;
  final double x, y;
  final int kat;
  final double? cikisYonu, kapiYonu, girisYonu;
  final bool cikis, nfc;
  final List<String> anahtar, numaralar;
  Nokta.fromJson(Map<String, dynamic> j)
      : id = j['id'],
        ad = j['ad'],
        tip = j['tip'] ?? 'kontrol',
        etiket = j['etiket'] ?? '',
        not = j['not'] ?? '',
        konumMetni = j['konumMetni'] ?? 'Konumunuz: ${j['ad']}.',
        x = (j['x'] as num).toDouble(),
        y = (j['y'] as num).toDouble(),
        kat = (j['kat'] ?? 0) as int,
        cikisYonu = j['cikisYonu'] == null ? null : (j['cikisYonu'] as num).toDouble(),
        kapiYonu = j['kapiYonu'] == null ? null : (j['kapiYonu'] as num).toDouble(),
        girisYonu = j['girisYonu'] == null ? null : (j['girisYonu'] as num).toDouble(),
        cikis = j['cikis'] == true,
        nfc = j['nfc'] == true,
        anahtar = List<String>.from(j['anahtar'] ?? []),
        numaralar = List<String>.from(j['numaralar'] ?? []);

  /// "Fuaye (HZ-82)" -> "Fuaye"
  String get kisaAd => ad.replaceAll(RegExp(r' \(.*\)$'), '');
}

class Kenar {
  final String to, tarif, uyari, tip;
  final double d;
  final bool dikey; // asansör / merdiven (katlar arası)
  Kenar(this.to, this.d, this.tarif, this.uyari, this.tip) : dikey = tip == 'asansor' || tip == 'merdiven';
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

  static const _evet = ['evet', 'tamam', 'onayla', 'onayliyorum', 'dogru', 'olur', 'aynen'];
  static const _hayir = ['hayir', 'yanlis', 'degil', 'vazgec'];
  static const _acil = ['acil', 'yangin', 'deprem', 'kacis', 'tahliye', 'imdat'];

  NavMotoru(this.harita, {this.onayIste = true}) {
    baslangicYonu = ((harita['baslangicYonu'] ?? 0) as num).toDouble();
    for (final k in (harita['katlar'] as List? ??
        [
          {'no': 0, 'ad': 'Zemin Kat'}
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
      final tarif = (j['tarif'] ?? '') as String;
      final uyari = (j['uyari'] ?? '') as String;
      final tip = (j['tip'] ?? 'koridor') as String;
      komsu[a]!.add(Kenar(b, d, tarif, uyari, tip));
      komsu[b]!.add(Kenar(a, d, (j['tarifGeri'] ?? tarif) as String, (j['uyariGeri'] ?? uyari) as String, tip));
    }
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

  String katAdi(int no) {
    for (final k in katlar) {
      if (k['no'] == no) return k['ad'] as String;
    }
    return no == 0 ? 'Zemin Kat' : '$no. Kat';
  }

  int get kalanNokta => hedef == null ? 0 : math.max(1, rota.skip(1).where(etiketli).length);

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

  String tarafSozu(String don) => switch (don) {
        'sag' => 'sağ tarafınızda',
        'sol' => 'sol tarafınızda',
        'duz' => 'tam karşınızda',
        _ => 'arkanızda',
      };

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

  String konumCumlesi(String id) => noktalar[id]!.konumMetni;

  bool etiketli(String id) {
    final n = noktalar[id];
    return n != null && (n.nfc || n.etiket.isNotEmpty);
  }

  /// Okunan etiketten nokta kimliği: "ID:HZ72", "https://site/?e=HZ72" (etikete yazılı bağlantı) veya UID
  String? etiketCoz(String ham) {
    final s = ham.trim();
    var m = RegExp(r'^ID:(.+)$', caseSensitive: false).firstMatch(s);
    if (m != null && noktalar.containsKey(m.group(1))) return m.group(1);
    m = RegExp(r'[?&#]e=([A-Za-z0-9_]+)').firstMatch(s);
    if (m != null && noktalar.containsKey(m.group(1)!.toUpperCase())) return m.group(1)!.toUpperCase();
    return etiketten[uidNorm(s)];
  }

  /// Rotada okutulacak bir sonraki nokta: ilk etiketli nokta (yoksa hedefin kendisi)
  int _sonrakiEtiketIndeksi() {
    for (var i = 1; i < rota.length; i++) {
      if (etiketli(rota[i])) return i;
    }
    return rota.length - 1;
  }

  String kapiAdi(Nokta n) => n.tip == 'merdiven' ? 'Merdiven' : (n.tip == 'asansor' ? 'Asansör' : 'Kapı');

  /// Bulunulan yerden bir sonraki ETİKETE kadar olan tüm yolu tek talimatta anlatır.
  /// Düz giden ardışık koridor parçaları birleştirilir, dönüşler "Sonra sağa dönün..." diye eklenir.
  Sonuc _adimTalimati() {
    final j = _sonrakiEtiketIndeksi();
    final parcalar = <String>[];
    final uyarilar = <String>[];
    double? y = yon;
    String? ilkTit;
    // grup: don, tarif, mesafe, kavis
    String? gDon;
    String gTarif = '';
    double gD = 0, gKavis = 0;
    bool grupVar = false;

    String titOf(String? d) => switch (d) { 'sag' => 'sag', 'sol' => 'sol', 'geri' => 'uyari', _ => 'kisa' };

    void yaz() {
      if (!grupVar) return;
      final adim = math.max(1, (gD / 0.7).round());
      final ilk = parcalar.isEmpty;
      final donSoz = switch (gDon) {
        'sag' => 'sağa dönün, ',
        'sol' => 'sola dönün, ',
        'geri' => 'arkanızı dönün, ',
        _ => null,
      };
      String t;
      if (donSoz != null) {
        t = '${ilk ? _buyukHarf(donSoz) : 'Sonra $donSoz'}$gTarif ilerleyin';
      } else {
        t = '${ilk ? _buyukHarf(gTarif) : 'Sonra $gTarif'}${gDon == 'duz' ? ' düz' : ''} ilerleyin';
      }
      t += ', yaklaşık $adim adım.';
      if (gKavis.abs() >= 15) t += ' Koridor bu arada ${gKavis > 0 ? 'sağa' : 'sola'} doğru kıvrılıyor.';
      parcalar.add(t);
      grupVar = false;
    }

    for (var i = 0; i < j; i++) {
      final a = rota[i], b = rota[i + 1];
      final k = kenar(a, b)!;
      if (k.uyari.isNotEmpty && !uyarilar.contains(k.uyari)) uyarilar.add(k.uyari);
      if (k.dikey) {
        yaz();
        parcalar.add('${k.tarif}.');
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
        gTarif = k.tarif;
        gD = k.d;
        gKavis = 0;
        ilkTit ??= titOf(don);
      }
      y = h;
    }
    yaz();

    final hedefN = noktalar[rota[j]]!;
    var s = parcalar.join(' ');
    if (etiketli(hedefN.id)) {
      s += hedefN.id == hedef ? ' ${hedefN.ad} kapısındaki etiketi okutun.' : ' Ardından ${hedefN.ad} etiketini okutun.';
    } else {
      s += ' Böylece ${hedefN.ad} önüne ulaşacaksınız.';
      if (hedefN.kapiYonu != null && y != null) s += ' ${kapiAdi(hedefN)} ${tarafSozu(donus(y, hedefN.kapiYonu!))}.';
      if (hedefN.not.isNotEmpty) s += ' ${hedefN.not}';
    }
    if (uyarilar.isNotEmpty) s += ' Dikkat: ${uyarilar.join(' ')}';
    final kalanEt = rota.skip(1).where(etiketli).length;
    if (kalanEt > 1) s += ' Hedefe kadar $kalanEt etiket var.';
    return Sonuc(s, titresim: ilkTit ?? 'kisa');
  }

  Sonuc _sonuc(String mesaj, {String? titresim, bool dinle = false}) {
    sonMesaj = mesaj;
    return Sonuc(mesaj, titresim: titresim, dinle: dinle);
  }

  Sonuc _rotaBaslat(String hedefId, {String onEk = 'Rota hesaplandı. '}) {
    bekleyenHedef = null;
    final hn = noktalar[hedefId]!;
    if (konum == null) {
      bekleyenHedef = hedefId;
      return _sonuc('Hedef kaydedildi: ${hn.ad}. Bulunduğunuz yerdeki etiketi okutun.', titresim: 'kisa');
    }
    hedef = hedefId;
    if (konum == hedefId) {
      hedef = null;
      acilMod = false;
      return _sonuc('Zaten ${hn.ad} noktasındasınız.', titresim: 'varis');
    }
    rota = dijkstra(konum!, hedefId);
    if (rota.isEmpty) {
      hedef = null;
      return _sonuc('Bu hedefe rota bulunamadı.', titresim: 'uyari');
    }
    var m = (rotaUzunlugu(rota) / 5).round() * 5;
    if (m == 0) m = 5;
    final katBilgi = hn.kat != noktalar[konum]!.kat ? ' Hedef ${_kucukHarfTr(katAdi(hn.kat))}ta.' : '';
    final t = _adimTalimati();
    return _sonuc('$onEk${hn.ad}, yaklaşık $m metre.$katBilgi ${t.mesaj}', titresim: t.titresim);
  }

  String _varisMesaji(Nokta n) {
    var s = 'Hedefinize ulaştınız. ${n.ad}.';
    if (n.kapiYonu != null && yon != null) s += ' ${kapiAdi(n)} ${tarafSozu(donus(yon!, n.kapiYonu!))}.';
    if (n.not.isNotEmpty) s += ' ${n.not}';
    return s;
  }

  /// Okuyucudan (BLE) gelen etiket UID'si
  Sonuc etiketOkundu(String uidHam) {
    final id = etiketCoz(uidHam);
    if (id == null) {
      final baglanti = RegExp(r'://|[?&#]e=|^ID:', caseSensitive: false).hasMatch(uidHam);
      final uid = baglanti ? '' : uidNorm(uidHam);
      return _sonuc(uid.isNotEmpty ? 'Tanımsız etiket. Kimlik: ${uid.split('').join(' ')}' : 'Bu etiket haritada tanımlı değil.',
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
        final msg = _varisMesaji(n) + (acilMod ? ' Binadan çıkışa ulaştınız.' : '');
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
        onEk = 'Rotadan çıktınız, yeni rota hesaplandı. ';
        tit = 'uyari';
      }
      final t = _adimTalimati();
      return _sonuc('$onEk${konumCumlesi(id)} ${t.mesaj}', titresim: tit ?? t.titresim);
    }
    if (bekleyenHedef != null) {
      final r = _rotaBaslat(bekleyenHedef!);
      return _sonuc('${konumCumlesi(id)} ${r.mesaj}', titresim: r.titresim);
    }
    return _sonuc('${konumCumlesi(id)} Nereye gitmek istersiniz?', titresim: 'kisa', dinle: true);
  }

  /// 1) oda numarası ("HZ 72", "yetmiş iki")  2) en uzun anahtar kelime  3) eşitlikte en yakın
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
      final l = sirali.where((p) => p.tip == 'hedef' && p.kat == k['no']).map((p) => p.kisaAd).toList();
      if (l.isNotEmpty) parcalar.add('${k['ad']}: ${l.join(', ')}');
    }
    return parcalar.join('. ');
  }

  /// En yakın çıkışa rota. acil=true ise acil durum söylemi ve uyarı titreşimi.
  Sonuc cikisRotasi({bool acil = true}) {
    if (konum == null) {
      return _sonuc(
          acil
              ? 'Acil durum. Konumunuz bilinmiyor. En yakın etiketi okutun, size en yakın çıkışı söyleyeceğim. Gerekirse yüksek sesle yardım isteyin.'
              : 'Konumunuz bilinmiyor. En yakın etiketi okutun.',
          titresim: 'uyari');
    }
    final c = enYakin(sirali.where((p) => p.cikis).map((p) => p.id).toList());
    if (c == null) return _sonuc('Haritada çıkış tanımlı değil.', titresim: 'uyari');
    bekleyenOnay = null;
    if (c == konum) {
      return _sonuc('${acil ? 'Acil durum. ' : ''}Bulunduğunuz yer bir çıkış: ${noktalar[c]!.ad}. ${noktalar[c]!.not}'.trim(),
          titresim: 'uyari');
    }
    acilMod = true;
    final r = _rotaBaslat(c, onEk: acil ? 'Acil çıkış rotası. En yakın çıkış: ' : 'En yakın çıkış: ');
    return _sonuc(r.mesaj, titresim: acil ? 'uyari' : r.titresim);
  }

  /// "Çevremde ne var": kapının tarafı + komşu noktalar yön ve adımla
  Sonuc cevre() {
    if (konum == null) return _sonuc('Konumunuz henüz bilinmiyor. En yakın etiketi okutun.', titresim: 'uyari');
    final n = noktalar[konum]!;
    final parca = <String>[konumCumlesi(konum!)];
    if (n.kapiYonu != null && yon != null) {
      parca.add('${n.kisaAd} kapısı ${tarafSozu(donus(yon!, n.kapiYonu!))}.');
    }
    final yakin = komsu[konum]!.map((k) {
      final m = noktalar[k.to]!;
      final adim = math.max(1, (k.d / 0.7).round());
      if (yon == null || k.dikey) return '${m.ad}, $adim adım';
      final yer = switch (donus(yon!, yonAcisi(konum!, k.to))) {
        'duz' => 'ileride',
        'sag' => 'sağda',
        'sol' => 'solda',
        _ => 'arkada',
      };
      return '$yer ${m.ad}, $adim adım';
    }).toList();
    parca.add('Yakınınızda: ${yakin.join('; ')}.');
    if (hedef != null) parca.add('Hedefiniz ${noktalar[hedef]!.ad}, $kalanNokta etiket kaldı.');
    return _sonuc(parca.join(' '));
  }

  /// Kullanıcının sesli komutu (konuşmadan metne çevrilmiş)
  Sonuc komut(String metin) {
    final n = normalizeTr(metin);
    final kelimeler = n.split(' ');
    bool varMi(List<String> l) => l.any(kelimeler.contains);
    if (n.isEmpty) return _sonuc('Sizi duyamadım. Tekrar deneyin.', titresim: 'uyari');

    if (varMi(_acil) || n.contains('acil cikis') || n.contains('en yakin cikis')) return cikisRotasi();
    if (varMi(['cikis', 'cikmak', 'disari', 'cik'])) return cikisRotasi(acil: false);
    if (bekleyenOnay != null) {
      final bek = bekleyenOnay!;
      if (varMi(_evet)) {
        bekleyenOnay = null;
        return _rotaBaslat(bek);
      }
      if (varMi(_hayir) && hedefBul(n) == null) {
        bekleyenOnay = null;
        return _sonuc('Tamam. Gitmek istediğiniz yeri tekrar söyleyin.', dinle: true);
      }
      bekleyenOnay = null;
    }
    if (n.contains('neredeyim') || n.contains('konumum')) {
      if (konum == null) {
        return _sonuc('Konumunuz henüz bilinmiyor. En yakın etiketi okutun.', titresim: 'uyari');
      }
      var m = konumCumlesi(konum!);
      if (hedef != null) m += ' Hedefiniz: ${noktalar[hedef]!.ad}, $kalanNokta etiket kaldı.';
      return _sonuc(m);
    }
    if (n.contains('yakinimda') || n.contains('cevrem') || n.contains('etrafim') || n.contains('ne var')) {
      return cevre();
    }
    if (n.contains('tekrar')) {
      return Sonuc(sonMesaj.isEmpty ? 'Henüz bir talimat yok.' : sonMesaj);
    }
    if (varMi(['iptal', 'dur', 'bitir'])) {
      hedef = null;
      rota = [];
      bekleyenHedef = null;
      acilMod = false;
      return _sonuc('Navigasyon iptal edildi.', titresim: 'uyari');
    }
    if (n.contains('nereye gidebilirim') || varMi(['hedefler', 'liste', 'yardim'])) {
      return _sonuc(
          'Gidebileceğiniz yerler. ${hedefListesi()}. Oda numarasını da söyleyebilirsiniz, örneğin H Z yetmiş iki.',
          dinle: true);
    }
    final h = hedefBul(n);
    if (h == null) {
      return _sonuc(
          'Anlayamadım. Örneğin, H Z yetmiş ikiye gitmek istiyorum diyebilirsiniz. Yerleri duymak için hedefler deyin.',
          titresim: 'uyari',
          dinle: true);
    }
    if (onayIste) {
      bekleyenOnay = h;
      return _sonuc('Hedef: ${noktalar[h]!.ad}. Onaylıyor musunuz? Evet veya hayır deyin.', dinle: true);
    }
    return _rotaBaslat(h);
  }
}
