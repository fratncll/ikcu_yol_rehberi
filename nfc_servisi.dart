// Telefonun kendi NFC okuyucusuyla etiket okuma.
// Android: uygulama açıkken sürekli dinler, telefonu etikete yaklaştırmak yeterli.
// iOS: Apple her okumada sistem penceresi açtırır; "ETİKET OKU" düğmesiyle başlatılır.
import 'dart:async';
import 'dart:convert';
import 'dart:io' show Platform;

import 'package:nfc_manager/nfc_manager.dart';

enum NfcDurum { yok, kapali, hazir, okuyor }

class NfcServisi {
  final void Function(String uid) etiketGeldi;
  final void Function(NfcDurum durum) durumDegisti;

  NfcDurum durum = NfcDurum.yok;
  bool _oturumAcik = false;
  String _sonUid = '';
  DateTime _sonZaman = DateTime.fromMillisecondsSinceEpoch(0);

  NfcServisi({required this.etiketGeldi, required this.durumDegisti});

  bool get iosMu => Platform.isIOS;

  void _durum(NfcDurum d) {
    durum = d;
    durumDegisti(d);
  }

  /// NFC var mı, açık mı? Android'de varsa sürekli dinlemeyi başlatır.
  Future<NfcDurum> baslat() async {
    bool var_;
    try {
      var_ = await NfcManager.instance.isAvailable();
    } catch (_) {
      var_ = false;
    }
    if (!var_) {
      // Android'de false: NFC donanımı yok YA DA ayarlardan kapalı
      _durum(NfcDurum.kapali);
      return durum;
    }
    _durum(NfcDurum.hazir);
    if (!iosMu) await _oturumBaslat();
    return durum;
  }

  /// iOS'ta düğmeyle çağrılır; Android'de oturum zaten açıktır.
  Future<void> tekOkuma() async {
    if (durum == NfcDurum.kapali || durum == NfcDurum.yok) return;
    await _oturumBaslat(iosMesaj: 'Telefonun üst kısmını etikete yaklaştırın');
  }

  Future<void> _oturumBaslat({String? iosMesaj}) async {
    if (_oturumAcik) return;
    _oturumAcik = true;
    _durum(NfcDurum.okuyor);
    await NfcManager.instance.startSession(
      alertMessage: iosMesaj ?? 'Etiketi okutun',
      onDiscovered: (NfcTag tag) async {
        // Önce etikete yazılı bağlantıya (…?e=HZ72) bak, yoksa UID'yi kullan
        final uid = _baglantiBul(tag.data) ?? _kimlikBul(tag.data);
        if (uid == null) return;
        final simdi = DateTime.now();
        // Telefon etiketin üstünde dururken aynı etiketi tekrar tekrar okumasın
        if (uid == _sonUid && simdi.difference(_sonZaman).inMilliseconds < 2500) return;
        _sonUid = uid;
        _sonZaman = simdi;
        etiketGeldi(uid);
        if (iosMu) {
          try {
            await NfcManager.instance.stopSession(alertMessage: 'Etiket okundu');
          } catch (_) {}
          _oturumAcik = false;
          _durum(NfcDurum.hazir);
        }
      },
      onError: (e) async {
        // iOS'ta pencere kapatılınca / zaman aşımında buraya düşer
        _oturumAcik = false;
        _durum(NfcDurum.hazir);
      },
    );
  }

  /// NDEF kayıtlarındaki bağlantıyı bulur. URI kaydının ilk baytı önek kodudur (0x04 = https://).
  String? _baglantiBul(Map<String, dynamic> veri) {
    final yuk = <List<int>>[];
    void topla(dynamic d) {
      if (d is Map) {
        final p = d['payload'];
        if (p is List && p.isNotEmpty) yuk.add(p.cast<int>());
        d.values.forEach(topla);
      } else if (d is List) {
        d.forEach(topla);
      }
    }

    topla(veri);
    for (final p in yuk) {
      final metin = utf8.decode(p.length > 1 ? p.sublist(1) : p, allowMalformed: true);
      if (RegExp(r'[?&#]e=[A-Za-z0-9_]+').hasMatch(metin)) return metin;
    }
    return null;
  }

  /// Etiket verisindeki "identifier" (UID) baytlarını bulur: nfca, mifareultralight, mifare (iOS)...
  String? _kimlikBul(Map<String, dynamic> veri) {
    List<int>? bul(dynamic d) {
      if (d is Map) {
        final id = d['identifier'];
        if (id is List && id.isNotEmpty) return id.cast<int>();
        for (final v in d.values) {
          final r = bul(v);
          if (r != null) return r;
        }
      }
      return null;
    }

    final baytlar = bul(veri);
    if (baytlar == null) return null;
    return baytlar.map((b) => b.toRadixString(16).padLeft(2, '0')).join().toUpperCase();
  }

  /// Uygulama arka plana geçince / kapanınca
  Future<void> durdur() async {
    if (!_oturumAcik) return;
    try {
      await NfcManager.instance.stopSession();
    } catch (_) {}
    _oturumAcik = false;
    if (durum == NfcDurum.okuyor) _durum(NfcDurum.hazir);
  }

  /// Uygulama öne gelince Android'de dinlemeye devam et
  Future<void> devam() async {
    if (!iosMu && durum == NfcDurum.hazir) await _oturumBaslat();
  }
}
