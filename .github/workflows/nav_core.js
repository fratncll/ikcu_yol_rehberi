// PATHLY navigasyon motoru — Türkçe / English (Flutter'daki lib/nav_motoru.dart ile aynı mantık)
(function (root) {
  function normalize(s) {
    return (s || '')
      .toLocaleLowerCase('tr-TR')
      .replace(/ç/g, 'c').replace(/ğ/g, 'g').replace(/ı/g, 'i')
      .replace(/ö/g, 'o').replace(/ş/g, 's').replace(/ü/g, 'u')
      .replace(/[âà]/g, 'a').replace(/[îì]/g, 'i').replace(/[ûù]/g, 'u')
      .replace(/[^a-z0-9]+/g, ' ')
      .trim();
  }
  function uidNorm(s) { return (s || '').toUpperCase().replace(/[^0-9A-F]/g, ''); }
  function buyukHarf(s) { return s ? s.charAt(0).toLocaleUpperCase('tr-TR') + s.slice(1) : s; }

  // ---- Sayılar: "yetmiş ikiye", "seventy two", "72" -> "72" ----
  const ONLAR = { yirmi: 20, otuz: 30, kirk: 40, elli: 50, altmis: 60, yetmis: 70, seksen: 80, doksan: 90,
    twenty: 20, thirty: 30, forty: 40, fifty: 50, sixty: 60, seventy: 70, eighty: 80, ninety: 90 };
  const BIRLER = { bir: 1, iki: 2, uc: 3, dort: 4, bes: 5, alti: 6, yedi: 7, sekiz: 8, dokuz: 9,
    one: 1, two: 2, three: 3, four: 4, five: 5, six: 6, seven: 7, eight: 8, nine: 9 };
  function onlarDegeri(w) {
    if (w === 'on' || w === 'ona' || w === 'onu' || w === 'ten') return 10;
    for (const k of Object.keys(ONLAR)) if (w.startsWith(k)) return ONLAR[k];
    return null;
  }
  function birlerDegeri(w) {
    if (!w) return null;
    for (const k of Object.keys(BIRLER)) if (w.startsWith(k)) return BIRLER[k];
    return null;
  }
  function sayilariBul(n) {
    const out = (n.match(/\d+/g) || []).slice();
    const k = n.split(' ');
    for (let i = 0; i < k.length; i++) {
      const o = onlarDegeri(k[i]);
      if (o != null) {
        let v = o;
        const b = birlerDegeri(k[i + 1]);
        if (b != null) { v += b; i++; }
        out.push(String(v));
      }
    }
    return out;
  }

  const EVET = ['evet', 'tamam', 'onayla', 'onayliyorum', 'dogru', 'olur', 'aynen',
    'yes', 'yeah', 'yep', 'okay', 'ok', 'sure', 'correct', 'confirm'];
  const HAYIR = ['hayir', 'yanlis', 'degil', 'vazgec', 'no', 'nope', 'wrong'];
  const ACIL = ['acil', 'yangin', 'deprem', 'kacis', 'tahliye', 'imdat', 'emergency', 'fire', 'earthquake', 'evacuate', 'evacuation'];
  const CIKIS = ['cikis', 'cikmak', 'disari', 'cik', 'exit', 'outside', 'leave'];
  const IPTAL = ['iptal', 'dur', 'bitir', 'cancel', 'stop'];
  const LISTE = ['hedefler', 'liste', 'yardim', 'destinations', 'places', 'list', 'help'];

  class NavMotoru {
    constructor(harita, opts) {
      this.h = harita;
      this.onayIste = !(opts && opts.onayIste === false);
      this.dil = (opts && opts.dil) === 'en' ? 'en' : 'tr';
      this.noktalar = {};
      this.etiketten = {};
      for (const n of harita.noktalar) {
        if (n.kat == null) n.kat = 0;
        this.noktalar[n.id] = n;
        if (n.etiket) this.etiketten[uidNorm(n.etiket)] = n.id;
      }
      this.komsu = {};
      for (const n of harita.noktalar) this.komsu[n.id] = [];
      for (const y of harita.yollar) {
        const dikey = y.tip === 'asansor' || y.tip === 'merdiven';
        const d = y.mesafe != null ? y.mesafe : this.mesafe(y.a, y.b);
        const ortak = { d, dikey, tip: y.tip || 'koridor' };
        this.komsu[y.a].push({ ...ortak, to: y.b, tarif: y.tarif || '', tarifEn: y.tarif_en || y.tarif || '',
          uyari: y.uyari || '', uyariEn: y.uyari_en || y.uyari || '' });
        this.komsu[y.b].push({ ...ortak, to: y.a, tarif: y.tarifGeri || y.tarif || '', tarifEn: y.tarifGeri_en || y.tarif_en || y.tarifGeri || '',
          uyari: y.uyariGeri || y.uyari || '', uyariEn: y.uyariGeri_en || y.uyari_en || y.uyari || '' });
      }
      this.sifirla();
    }

    // ---- Dil ----
    get en() { return this.dil === 'en'; }
    L(tr, en) { return this.en ? en : tr; }
    ad(id) { const n = this.noktalar[id]; return (this.en && n.ad_en) || n.ad; }
    // Cümle içinde doğal İngilizce: "the west stairs", "classroom HZ-72", "the foyer (HZ-82)"
    adC(id) {
      if (!this.en) return this.ad(id);
      const a = this.ad(id);
      if (/^(Room|Classroom) /.test(a)) return a.charAt(0).toLowerCase() + a.slice(1);
      if (/^HZ-/.test(a)) return a;
      return 'the ' + a.split(' ').map(w => /\d|^[A-Z]{2,}|^\(/.test(w) ? w : w.toLowerCase()).join(' ');
    }
    kisaAd(id) { return this.ad(id).replace(/ \(.*\)$/, ''); }
    notu(n) { return (this.en ? n.not_en : n.not) || ''; }
    konumCumlesi(id) { const n = this.noktalar[id]; return (this.en ? n.konumMetni_en : n.konumMetni) || this.L('Konumunuz: ', 'You are at: ') + this.ad(id) + '.'; }
    tarifi(k) { return this.en ? k.tarifEn : k.tarif; }
    uyarisi(k) { return this.en ? k.uyariEn : k.uyari; }
    katAdi(no) {
      const k = (this.h.katlar || []).find(k => k.no === no);
      if (this.en) return k && k.ad_en ? k.ad_en.toLowerCase() : (no === 0 ? 'ground floor' : 'floor ' + no);
      return k ? k.ad.toLocaleLowerCase('tr-TR') : (no === 0 ? 'zemin kat' : no + '. kat');
    }
    etiketSay(k) { return this.en ? k + (k === 1 ? ' tag' : ' tags') : k + ' etiket'; }
    kapiAdi(n) {
      if (this.en) return n.tip === 'merdiven' ? 'The stairs are' : n.tip === 'asansor' ? 'The elevator is' : 'The door is';
      return n.tip === 'merdiven' ? 'Merdiven' : n.tip === 'asansor' ? 'Asansör' : 'Kapı';
    }
    tarafSozu(don) {
      return this.en ? { sag: 'on your right', sol: 'on your left', duz: 'straight ahead', geri: 'behind you' }[don]
        : { sag: 'sağ tarafınızda', sol: 'sol tarafınızda', duz: 'tam karşınızda', geri: 'arkanızda' }[don];
    }
    kapiCumlesi(n, yon) {
      if (n.kapiYonu == null || yon == null) return '';
      return ' ' + this.kapiAdi(n) + ' ' + this.tarafSozu(this.donus(yon, n.kapiYonu)) + '.';
    }

    sifirla() {
      this.konum = null; this.yon = null; this.hedef = null; this.rota = []; this.acilMod = false;
      this.bekleyenOnay = null; this.bekleyenHedef = null; this.sonMesaj = '';
    }

    // ---- Etiket ----
    etiketli(id) { const n = this.noktalar[id]; return !!(n && (n.nfc || n.etiket)); }
    // "ID:HZ72", "https://site/?e=HZ72" (etikete yazılı bağlantı) veya UID
    etiketCoz(ham) {
      const s = String(ham || '').trim();
      let m = s.match(/^ID:(.+)$/i);
      if (m && this.noktalar[m[1]]) return m[1];
      m = s.match(/[?&#]e=([A-Za-z0-9_]+)/);
      if (m && this.noktalar[m[1].toUpperCase()]) return m[1].toUpperCase();
      return this.etiketten[uidNorm(s)] || null;
    }
    durumAl() {
      return { konum: this.konum, yon: this.yon, hedef: this.hedef, rota: this.rota, bekleyenHedef: this.bekleyenHedef,
        acilMod: this.acilMod, sonMesaj: this.sonMesaj, zaman: Date.now() };
    }
    durumYukle(d) {
      if (!d || Date.now() - (d.zaman || 0) > 2 * 3600 * 1000) return false;
      if (d.konum && !this.noktalar[d.konum]) return false;
      Object.assign(this, { konum: d.konum || null, yon: d.yon == null ? null : d.yon, hedef: d.hedef || null,
        rota: (d.rota || []).filter(id => this.noktalar[id]), bekleyenHedef: d.bekleyenHedef || null,
        acilMod: !!d.acilMod, sonMesaj: d.sonMesaj || '' });
      return true;
    }

    // ---- Geometri ----
    mesafe(a, b) { const A = this.noktalar[a], B = this.noktalar[b]; return Math.hypot(B.x - A.x, B.y - A.y); }
    yonAcisi(a, b) {   // 0 = krokide yukarı, 90 = sağ
      const A = this.noktalar[a], B = this.noktalar[b];
      return (Math.atan2(B.x - A.x, B.y - A.y) * 180 / Math.PI + 360) % 360;
    }
    kenar(a, b) { return (this.komsu[a] || []).find(k => k.to === b); }
    varisYonu(a, b) {
      const k = this.kenar(a, b);
      if (k && k.dikey) { const c = this.noktalar[b].cikisYonu; return c == null ? null : c; }
      return this.yonAcisi(a, b);
    }
    fark(gelis, gidis) { return ((gidis - gelis + 540) % 360) - 180; }
    donus(gelis, gidis) {
      const f = this.fark(gelis, gidis);
      if (Math.abs(f) <= 35) return 'duz';
      if (Math.abs(f) >= 145) return 'geri';
      return f > 0 ? 'sag' : 'sol';
    }

    // ---- Rota ----
    dijkstraTum(bas) {
      const dist = {}, prev = {}, Q = new Set(Object.keys(this.noktalar));
      for (const k of Q) dist[k] = Infinity;
      dist[bas] = 0;
      while (Q.size) {
        let u = null;
        for (const k of Q) if (u === null || dist[k] < dist[u]) u = k;
        if (dist[u] === Infinity) break;
        Q.delete(u);
        for (const e of this.komsu[u]) {
          const alt = dist[u] + e.d;
          if (alt < dist[e.to]) { dist[e.to] = alt; prev[e.to] = u; }
        }
      }
      return { dist, prev };
    }
    dijkstra(bas, son) {
      const { dist, prev } = this.dijkstraTum(bas);
      if (dist[son] === Infinity) return [];
      const yol = [son];
      while (yol[0] !== bas) yol.unshift(prev[yol[0]]);
      return yol;
    }
    enYakin(adaylar) {
      if (adaylar.length <= 1 || !this.konum) return adaylar[0] || null;
      const { dist } = this.dijkstraTum(this.konum);
      return adaylar.slice().sort((a, b) => dist[a] - dist[b])[0];
    }
    rotaUzunlugu(r) { let t = 0; for (let i = 1; i < r.length; i++) { const k = this.kenar(r[i - 1], r[i]); if (!k.dikey) t += k.d; } return t; }
    kalanNokta() { if (!this.hedef) return 0; return Math.max(1, this.rota.slice(1).filter(id => this.etiketli(id)).length); }
    sonrakiEtiketIndeksi() {
      for (let i = 1; i < this.rota.length; i++) if (this.etiketli(this.rota[i])) return i;
      return this.rota.length - 1;
    }

    // Bulunulan yerden bir sonraki ETİKETE kadar olan yolu tek talimatta anlatır.
    adimTalimati() {
      const j = this.sonrakiEtiketIndeksi();
      const parcalar = [], uyarilar = [];
      let yon = this.yon, grup = null, ilkTit = null;
      const titOf = d => d === 'sag' ? 'sag' : d === 'sol' ? 'sol' : d === 'geri' ? 'uyari' : 'kisa';
      const yaz = g => {
        if (!g) return;
        const adim = Math.max(1, Math.round(g.d / 0.7));
        const ilk = parcalar.length === 0;
        let t;
        if (this.en) {
          const donSoz = { sag: 'turn right and walk ', sol: 'turn left and walk ', geri: 'turn around and walk ' }[g.don];
          const govde = donSoz ? donSoz + g.tarif : (g.don === 'duz' ? 'walk straight ' : 'walk ') + g.tarif;
          t = (ilk ? buyukHarf(govde) : 'Then ' + govde) + ', about ' + adim + ' steps.';
          if (Math.abs(g.kavis) >= 15) t += ' The corridor curves to the ' + (g.kavis > 0 ? 'right' : 'left') + ' along the way.';
        } else {
          const donSoz = { sag: 'sağa dönün, ', sol: 'sola dönün, ', geri: 'arkanızı dönün, ' }[g.don];
          if (donSoz) t = (ilk ? buyukHarf(donSoz) : 'Sonra ' + donSoz) + g.tarif + ' ilerleyin';
          else t = (ilk ? buyukHarf(g.tarif) : 'Sonra ' + g.tarif) + (g.don === 'duz' ? ' düz' : '') + ' ilerleyin';
          t += ', yaklaşık ' + adim + ' adım.';
          if (Math.abs(g.kavis) >= 15) t += ' Koridor bu arada ' + (g.kavis > 0 ? 'sağa' : 'sola') + ' doğru kıvrılıyor.';
        }
        parcalar.push(t);
      };
      for (let i = 0; i < j; i++) {
        const a = this.rota[i], b = this.rota[i + 1], k = this.kenar(a, b);
        const uy = this.uyarisi(k);
        if (uy && !uyarilar.includes(uy)) uyarilar.push(uy);
        if (k.dikey) {
          yaz(grup); grup = null;
          parcalar.push(this.tarifi(k) + '.');
          if (!ilkTit) ilkTit = 'uyari';
          yon = this.varisYonu(a, b);
          continue;
        }
        const h = this.yonAcisi(a, b);
        const don = yon == null ? null : this.donus(yon, h);
        const f = yon == null ? 0 : this.fark(yon, h);
        if (grup && don === 'duz') { grup.d += k.d; grup.kavis += f; }
        else { yaz(grup); grup = { don, tarif: this.tarifi(k), d: k.d, kavis: 0 }; if (!ilkTit) ilkTit = titOf(don); }
        yon = h;
      }
      yaz(grup);
      const hedefN = this.noktalar[this.rota[j]], hAd = this.ad(hedefN.id);
      let s = parcalar.join(' ');
      if (this.etiketli(hedefN.id)) {
        if (hedefN.id === this.hedef) s += this.L(' ' + hAd + ' kapısındaki etiketi okutun.', ' Scan the tag at the door of ' + this.adC(hedefN.id) + '.');
        else s += this.L(' Ardından ' + hAd + ' etiketini okutun.', ' Then scan the tag at ' + this.adC(hedefN.id) + '.');
      } else {
        s += this.L(' Böylece ' + hAd + ' önüne ulaşacaksınız.', ' You will then reach ' + this.adC(hedefN.id) + '.');
        s += this.kapiCumlesi(hedefN, yon);
        const nt = this.notu(hedefN); if (nt) s += ' ' + nt;
      }
      if (uyarilar.length) s += this.L(' Dikkat: ', ' Caution: ') + uyarilar.join(' ');
      const kalanEt = this.rota.slice(1).filter(id => this.etiketli(id)).length;
      if (kalanEt > 1) s += this.L(' Hedefe kadar ' + kalanEt + ' etiket var.', ' ' + kalanEt + ' tags left on this route.');
      return { metin: s, titresim: ilkTit || 'kisa' };
    }

    _sonuc(mesaj, titresim, dinle) { this.sonMesaj = mesaj; return { mesaj, titresim: titresim || null, dinle: !!dinle }; }

    _rotaBaslat(hedefId, onEk) {
      this.bekleyenHedef = null;
      const hn = this.noktalar[hedefId], ad = this.ad(hedefId);
      if (!this.konum) { this.bekleyenHedef = hedefId; return this._sonuc(this.L('Hedef kaydedildi: ' + ad + '. Bulunduğunuz yerdeki etiketi okutun.', 'Destination saved: ' + ad + '. Scan the tag where you are.'), 'kisa'); }
      this.hedef = hedefId;
      if (this.konum === hedefId) { this.hedef = null; this.acilMod = false; return this._sonuc(this.L('Zaten ' + ad + ' noktasındasınız.', 'You are already at ' + this.adC(hedefId) + '.'), 'varis'); }
      this.rota = this.dijkstra(this.konum, hedefId);
      if (!this.rota.length) { this.hedef = null; return this._sonuc(this.L('Bu hedefe rota bulunamadı.', 'No route was found to this destination.'), 'uyari'); }
      const m = Math.round(this.rotaUzunlugu(this.rota) / 5) * 5 || 5;
      const katBilgi = hn.kat !== this.noktalar[this.konum].kat ? this.L(' Hedef ' + this.katAdi(hn.kat) + 'ta.', ' The destination is on the ' + this.katAdi(hn.kat) + '.') : '';
      const t = this.adimTalimati();
      const bas = onEk || this.L('Rota hesaplandı. ', 'Route calculated. ');
      return this._sonuc(bas + ad + this.L(', yaklaşık ' + m + ' metre.', ', about ' + m + ' meters.') + katBilgi + ' ' + t.metin, t.titresim);
    }
    varisMesaji(n) {
      let s = this.L('Hedefinize ulaştınız. ', 'You have arrived at your destination. ') + this.ad(n.id) + '.';
      s += this.kapiCumlesi(n, this.yon);
      const nt = this.notu(n); if (nt) s += ' ' + nt;
      return s;
    }

    etiketOkundu(uidHam) {
      const id = this.etiketCoz(uidHam);
      if (!id) {
        const u = /:\/\/|[?&#]e=|^ID:/i.test(String(uidHam)) ? '' : uidNorm(uidHam);
        return this._sonuc(u ? this.L('Tanımsız etiket. Kimlik: ', 'Unknown tag. ID: ') + u.split('').join(' ')
          : this.L('Bu etiket haritada tanımlı değil.', 'This tag is not on the map.'), 'uyari');
      }
      const onceki = this.konum;
      if (onceki && onceki !== id) {
        const iRota = this.rota.indexOf(id);
        if (this.kenar(onceki, id)) this.yon = this.varisYonu(onceki, id);
        else if (iRota > 0) this.yon = this.varisYonu(this.rota[iRota - 1], id);
        else this.yon = null;
      } else if (!onceki) {
        const gn = this.noktalar[id];
        this.yon = gn.tip === 'giris' ? (gn.girisYonu != null ? gn.girisYonu : (this.h.baslangicYonu || 0)) : null;
      }
      this.konum = id;
      const n = this.noktalar[id];

      if (this.hedef) {
        if (id === this.hedef) {
          const msg = this.varisMesaji(n) + (this.acilMod ? this.L(' Binadan çıkışa ulaştınız.', ' You have reached an exit.') : '');
          this.hedef = null; this.rota = []; this.acilMod = false;
          return this._sonuc(msg, 'varis');
        }
        let onEk = '', tit = null;
        const i = this.rota.indexOf(id);
        if (i >= 0) this.rota = this.rota.slice(i);
        else {
          this.rota = this.dijkstra(id, this.hedef);
          onEk = this.L('Rotadan çıktınız, yeni rota hesaplandı. ', 'You are off route, a new route has been calculated. ');
          tit = 'uyari';
        }
        const t = this.adimTalimati();
        return this._sonuc(onEk + this.konumCumlesi(id) + ' ' + t.metin, tit || t.titresim);
      }
      if (this.bekleyenHedef) {
        const r = this._rotaBaslat(this.bekleyenHedef);
        return this._sonuc(this.konumCumlesi(id) + ' ' + r.mesaj, r.titresim);
      }
      return this._sonuc(this.konumCumlesi(id) + this.L(' Nereye gitmek istersiniz?', ' Where would you like to go?'), 'kisa', true);
    }

    // 1) oda numarası  2) en uzun anahtar kelime (TR + EN)  3) eşitlikte en yakın
    hedefBul(n) {
      const sayilar = sayilariBul(n);
      if (sayilar.length) {
        const s = this.h.noktalar.filter(p => (p.numaralar || []).some(x => sayilar.includes(x))).map(p => p.id);
        if (s.length) return this.enYakin(s);
      }
      let adaylar = [], enUz = 0;
      for (const p of this.h.noktalar) for (const a of [...(p.anahtar || []), ...(p.anahtar_en || [])]) {
        const an = normalize(a);
        if (!an || !(' ' + n + ' ').includes(' ' + an)) continue;
        if (an.length > enUz) { enUz = an.length; adaylar = [p.id]; }
        else if (an.length === enUz && !adaylar.includes(p.id)) adaylar.push(p.id);
      }
      return this.enYakin(adaylar);
    }
    hedefListesi() {
      const out = [];
      for (const k of (this.h.katlar || [{ no: 0, ad: 'Zemin Kat', ad_en: 'Ground Floor' }])) {
        const l = this.h.noktalar.filter(p => p.tip === 'hedef' && p.kat === k.no).map(p => this.kisaAd(p.id));
        if (l.length) out.push((this.en ? (k.ad_en || k.ad) : k.ad) + ': ' + l.join(', '));
      }
      return out.join('. ');
    }

    acilCikis(acil = true) {
      if (!this.konum) return this._sonuc(acil
        ? this.L('Acil durum. Konumunuz bilinmiyor. En yakın etiketi okutun, size en yakın çıkışı söyleyeceğim. Gerekirse yüksek sesle yardım isteyin.',
          'Emergency. Your location is unknown. Scan the nearest tag and I will tell you the nearest exit. Call out for help if needed.')
        : this.L('Konumunuz bilinmiyor. En yakın etiketi okutun.', 'Your location is unknown. Scan the nearest tag.'), 'uyari');
      const c = this.enYakin(this.h.noktalar.filter(p => p.cikis).map(p => p.id));
      if (!c) return this._sonuc(this.L('Haritada çıkış tanımlı değil.', 'No exit is defined on the map.'), 'uyari');
      this.bekleyenOnay = null;
      if (c === this.konum) {
        const nt = this.notu(this.noktalar[c]);
        return this._sonuc(((acil ? this.L('Acil durum. ', 'Emergency. ') : '') + this.L('Bulunduğunuz yer bir çıkış: ', 'You are at an exit, ') + this.ad(c) + '. ' + nt).trim(), 'uyari');
      }
      this.acilMod = true;
      const r = this._rotaBaslat(c, acil ? this.L('Acil çıkış rotası. En yakın çıkış: ', 'Emergency exit route. Nearest exit: ') : this.L('En yakın çıkış: ', 'Nearest exit: '));
      return this._sonuc(r.mesaj, acil ? 'uyari' : r.titresim);
    }

    cevre() {
      if (!this.konum) return this._sonuc(this.L('Konumunuz henüz bilinmiyor. En yakın etiketi okutun.', 'Your location is not known yet. Scan the nearest tag.'), 'uyari');
      const n = this.noktalar[this.konum];
      const parca = [this.konumCumlesi(this.konum)];
      if (n.kapiYonu != null && this.yon != null) {
        const taraf = this.tarafSozu(this.donus(this.yon, n.kapiYonu));
        parca.push(this.en ? 'The door of ' + this.adC(n.id).replace(/ \(.*\)$/, '') + ' is ' + taraf + '.' : this.kisaAd(n.id) + ' kapısı ' + taraf + '.');
      }
      const yakin = this.komsu[this.konum].map(k => {
        const ad = this.ad(k.to), adim = Math.max(1, Math.round(k.d / 0.7));
        if (this.yon == null || k.dikey) return this.L(ad + ', ' + adim + ' adım', ad + ', ' + adim + ' steps');
        const d = this.donus(this.yon, this.yonAcisi(this.konum, k.to));
        return this.en ? ad + ' ' + { duz: 'ahead', sag: 'on your right', sol: 'on your left', geri: 'behind you' }[d] + ', ' + adim + ' steps'
          : { duz: 'ileride', sag: 'sağda', sol: 'solda', geri: 'arkada' }[d] + ' ' + ad + ', ' + adim + ' adım';
      });
      parca.push(this.L('Yakınınızda: ', 'Nearby: ') + yakin.join('; ') + '.');
      if (this.hedef) parca.push(this.L('Hedefiniz ' + this.ad(this.hedef) + ', ' + this.kalanNokta() + ' etiket kaldı.', 'Your destination is ' + this.ad(this.hedef) + ', ' + this.etiketSay(this.kalanNokta()) + ' left.'));
      return this._sonuc(parca.join(' '));
    }

    komut(metin) {
      const n = normalize(metin);
      const kelimeler = n.split(' ');
      const varMi = (liste) => liste.some(w => kelimeler.includes(w));
      if (!n) return this._sonuc(this.L('Sizi duyamadım. Tekrar deneyin.', "I couldn't hear you. Please try again."), 'uyari');

      if (varMi(ACIL) || n.includes('acil cikis') || n.includes('en yakin cikis') || n.includes('nearest exit')) return this.acilCikis(true);
      if (varMi(CIKIS) || n.includes('way out')) return this.acilCikis(false);
      if (this.bekleyenOnay) {
        const bek = this.bekleyenOnay;
        if (varMi(EVET)) { this.bekleyenOnay = null; return this._rotaBaslat(bek); }
        if (varMi(HAYIR) && !this.hedefBul(n)) { this.bekleyenOnay = null; return this._sonuc(this.L('Tamam. Gitmek istediğiniz yeri tekrar söyleyin.', 'Okay. Please say where you want to go again.'), null, true); }
        this.bekleyenOnay = null;
      }
      if (n.includes('neredeyim') || n.includes('konumum') || n.includes('where am i') || n.includes('my location')) {
        if (!this.konum) return this._sonuc(this.L('Konumunuz henüz bilinmiyor. En yakın etiketi okutun.', 'Your location is not known yet. Scan the nearest tag.'), 'uyari');
        let m = this.konumCumlesi(this.konum);
        if (this.hedef) m += this.L(' Hedefiniz: ' + this.ad(this.hedef) + ', ' + this.kalanNokta() + ' etiket kaldı.', ' Your destination: ' + this.ad(this.hedef) + ', ' + this.etiketSay(this.kalanNokta()) + ' left.');
        return this._sonuc(m);
      }
      if (n.includes('yakinimda') || n.includes('cevrem') || n.includes('etrafim') || n.includes('ne var')
        || n.includes('around me') || n.includes('nearby') || n.includes('near me') || n.includes('surround')) return this.cevre();
      if (n.includes('tekrar') || n.includes('repeat') || n.includes('say again') || n.includes('again')) return { mesaj: this.sonMesaj || this.L('Henüz bir talimat yok.', 'There are no instructions yet.'), titresim: null, dinle: false };
      if (varMi(IPTAL)) { this.hedef = null; this.rota = []; this.bekleyenHedef = null; this.acilMod = false; return this._sonuc(this.L('Navigasyon iptal edildi.', 'Navigation cancelled.'), 'uyari'); }
      if (n.includes('nereye gidebilirim') || n.includes('where can i go') || varMi(LISTE)) {
        return this._sonuc(this.L('Gidebileceğiniz yerler. ' + this.hedefListesi() + '. Oda numarasını da söyleyebilirsiniz, örneğin H Z yetmiş iki.',
          'Places you can go. ' + this.hedefListesi() + '. You can also say a room number, for example H Z seventy two.'), null, true);
      }
      const hedef = this.hedefBul(n);
      if (!hedef) return this._sonuc(this.L('Anlayamadım. Örneğin, H Z yetmiş ikiye gitmek istiyorum diyebilirsiniz. Yerleri duymak için hedefler deyin.',
        "Sorry, I didn't understand. For example, say: take me to H Z seventy two. Say destinations to hear the places."), 'uyari', true);
      if (this.onayIste) {
        this.bekleyenOnay = hedef;
        return this._sonuc(this.L('Hedef: ' + this.ad(hedef) + '. Onaylıyor musunuz? Evet veya hayır deyin.', 'Destination: ' + this.ad(hedef) + '. Do you confirm? Say yes or no.'), null, true);
      }
      return this._rotaBaslat(hedef);
    }
  }

  const api = { NavMotoru, normalize, uidNorm, sayilariBul };
  if (typeof module !== 'undefined' && module.exports) module.exports = api;
  else root.NavCore = api;
})(this);
