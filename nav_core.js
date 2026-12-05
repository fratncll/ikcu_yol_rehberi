// Fakülte navigasyon motoru (Flutter'daki lib/nav_motoru.dart ile aynı mantık)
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

  const ONLAR = { on: 10, yirmi: 20, otuz: 30, kirk: 40, elli: 50, altmis: 60, yetmis: 70, seksen: 80, doksan: 90 };
  const BIRLER = { bir: 1, iki: 2, uc: 3, dort: 4, bes: 5, alti: 6, yedi: 7, sekiz: 8, dokuz: 9 };
  // "hz yetmis ikiye", "72", "hz-72" -> ["72"]  (Türkçe ekleri tolere eder)
  function onlarDegeri(w) {
    if (w === 'on' || w === 'ona' || w === 'onu') return 10;
    for (const k of Object.keys(ONLAR)) if (k !== 'on' && w.startsWith(k)) return ONLAR[k];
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

  const EVET = ['evet', 'tamam', 'onayla', 'onayliyorum', 'dogru', 'olur', 'aynen'];
  const HAYIR = ['hayir', 'yanlis', 'degil', 'vazgec'];
  const ACIL = ['acil', 'yangin', 'deprem', 'kacis', 'tahliye', 'imdat'];

  class NavMotoru {
    constructor(harita, opts) {
      this.h = harita;
      this.onayIste = !(opts && opts.onayIste === false);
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
        this.komsu[y.a].push({ to: y.b, d, dikey, tip: y.tip || 'koridor', tarif: y.tarif || '', uyari: y.uyari || '' });
        this.komsu[y.b].push({ to: y.a, d, dikey, tip: y.tip || 'koridor', tarif: y.tarifGeri || y.tarif || '', uyari: y.uyariGeri || y.uyari || '' });
      }
      this.sifirla();
    }
    sifirla() {
      this.konum = null; this.yon = null; this.hedef = null; this.rota = []; this.acilMod = false;
      this.bekleyenOnay = null; this.bekleyenHedef = null; this.sonMesaj = '';
    }
    mesafe(a, b) { const A = this.noktalar[a], B = this.noktalar[b]; return Math.hypot(B.x - A.x, B.y - A.y); }
    // 0 = +y (krokide yukarı), 90 = +x (sağ)
    yonAcisi(a, b) {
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
    kapiAdi(n) { return n.tip === 'merdiven' ? 'Merdiven' : n.tip === 'asansor' ? 'Asansör' : 'Kapı'; }
    tarafSozu(don) { return { sag: 'sağ tarafınızda', sol: 'sol tarafınızda', duz: 'tam karşınızda', geri: 'arkanızda' }[don]; }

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
    konumCumlesi(id) { const n = this.noktalar[id]; return n.konumMetni || ('Konumunuz: ' + n.ad + '.'); }
    kalanNokta() { if (!this.hedef) return 0; return Math.max(1, this.rota.slice(1).filter(id => this.etiketli(id)).length); }

    etiketli(id) { const n = this.noktalar[id]; return !!(n && (n.nfc || n.etiket)); }
    // Okunan etiketten nokta kimliği: "ID:HZ72", "https://site/?e=HZ72" (etikete yazılı bağlantı) veya UID
    etiketCoz(ham) {
      const s = String(ham || '').trim();
      let m = s.match(/^ID:(.+)$/i);
      if (m && this.noktalar[m[1]]) return m[1];
      m = s.match(/[?&#]e=([A-Za-z0-9_]+)/);
      if (m && this.noktalar[m[1].toUpperCase()]) return m[1].toUpperCase();
      return this.etiketten[uidNorm(s)] || null;
    }
    // Sayfa yeniden açılınca (iPhone'da etiket her okutulduğunda yeni sekme açılır) rota kaybolmasın
    durumAl() {
      return { konum: this.konum, yon: this.yon, hedef: this.hedef, rota: this.rota, bekleyenHedef: this.bekleyenHedef,
        acilMod: this.acilMod, sonMesaj: this.sonMesaj, zaman: Date.now() };
    }
    durumYukle(d) {
      if (!d || Date.now() - (d.zaman || 0) > 2 * 3600 * 1000) return false;   // 2 saatten eskiyse unut
      if (d.konum && !this.noktalar[d.konum]) return false;
      Object.assign(this, { konum: d.konum || null, yon: d.yon == null ? null : d.yon, hedef: d.hedef || null,
        rota: (d.rota || []).filter(id => this.noktalar[id]), bekleyenHedef: d.bekleyenHedef || null,
        acilMod: !!d.acilMod, sonMesaj: d.sonMesaj || '' });
      return true;
    }
    // Rotada okutulacak bir sonraki nokta: ilk etiketli nokta (yoksa hedefin kendisi)
    sonrakiEtiketIndeksi() {
      for (let i = 1; i < this.rota.length; i++) if (this.etiketli(this.rota[i])) return i;
      return this.rota.length - 1;
    }

    // Bulunulan yerden bir sonraki ETİKETE kadar olan tüm yolu tek talimatta anlatır.
    // Düz giden ardışık koridor parçaları birleştirilir, dönüşler "Sonra sağa dönün..." diye eklenir.
    adimTalimati() {
      const j = this.sonrakiEtiketIndeksi();
      const parcalar = [], uyarilar = [];
      let yon = this.yon, grup = null, ilkTit = null;
      const titOf = d => d === 'sag' ? 'sag' : d === 'sol' ? 'sol' : d === 'geri' ? 'uyari' : 'kisa';
      const yaz = g => {
        if (!g) return;
        const adim = Math.max(1, Math.round(g.d / 0.7));
        const ilk = parcalar.length === 0;
        const donSoz = { sag: 'sağa dönün, ', sol: 'sola dönün, ', geri: 'arkanızı dönün, ' }[g.don];
        let t;
        if (donSoz) t = (ilk ? buyukHarf(donSoz) : 'Sonra ' + donSoz) + g.tarif + ' ilerleyin';
        else t = (ilk ? buyukHarf(g.tarif) : 'Sonra ' + g.tarif) + (g.don === 'duz' ? ' düz' : '') + ' ilerleyin';
        t += ', yaklaşık ' + adim + ' adım.';
        if (Math.abs(g.kavis) >= 15) t += ' Koridor bu arada ' + (g.kavis > 0 ? 'sağa' : 'sola') + ' doğru kıvrılıyor.';
        parcalar.push(t);
      };
      for (let i = 0; i < j; i++) {
        const a = this.rota[i], b = this.rota[i + 1], k = this.kenar(a, b);
        if (k.uyari && !uyarilar.includes(k.uyari)) uyarilar.push(k.uyari);
        if (k.dikey) {
          yaz(grup); grup = null;
          parcalar.push(k.tarif + '.');
          if (!ilkTit) ilkTit = 'uyari';
          yon = this.varisYonu(a, b);
          continue;
        }
        const h = this.yonAcisi(a, b);
        const don = yon == null ? null : this.donus(yon, h);
        const f = yon == null ? 0 : this.fark(yon, h);
        if (grup && don === 'duz') { grup.d += k.d; grup.kavis += f; }
        else { yaz(grup); grup = { don, tarif: k.tarif, d: k.d, kavis: 0 }; if (!ilkTit) ilkTit = titOf(don); }
        yon = h;
      }
      yaz(grup);
      const hedefN = this.noktalar[this.rota[j]];
      let s = parcalar.join(' ');
      if (this.etiketli(hedefN.id)) {
        s += hedefN.id === this.hedef ? ' ' + hedefN.ad + ' kapısındaki etiketi okutun.' : ' Ardından ' + hedefN.ad + ' etiketini okutun.';
      } else {
        s += ' Böylece ' + hedefN.ad + ' önüne ulaşacaksınız.';
        if (hedefN.kapiYonu != null && yon != null) s += ' ' + this.kapiAdi(hedefN) + ' ' + this.tarafSozu(this.donus(yon, hedefN.kapiYonu)) + '.';
        if (hedefN.not) s += ' ' + hedefN.not;
      }
      if (uyarilar.length) s += ' Dikkat: ' + uyarilar.join(' ');
      const kalanEt = this.rota.slice(1).filter(id => this.etiketli(id)).length;
      if (kalanEt > 1) s += ' Hedefe kadar ' + kalanEt + ' etiket var.';
      return { metin: s, titresim: ilkTit || 'kisa' };
    }
    _sonuc(mesaj, titresim, dinle) { this.sonMesaj = mesaj; return { mesaj, titresim: titresim || null, dinle: !!dinle }; }

    _rotaBaslat(hedefId, onEk) {
      this.bekleyenHedef = null;
      const hn = this.noktalar[hedefId], ad = hn.ad;
      if (!this.konum) { this.bekleyenHedef = hedefId; return this._sonuc('Hedef kaydedildi: ' + ad + '. Bulunduğunuz yerdeki etiketi okutun.', 'kisa'); }
      this.hedef = hedefId;
      if (this.konum === hedefId) { this.hedef = null; this.acilMod = false; return this._sonuc('Zaten ' + ad + ' noktasındasınız.', 'varis'); }
      this.rota = this.dijkstra(this.konum, hedefId);
      if (!this.rota.length) { this.hedef = null; return this._sonuc('Bu hedefe rota bulunamadı.', 'uyari'); }
      const m = Math.round(this.rotaUzunlugu(this.rota) / 5) * 5 || 5;
      const katBilgi = hn.kat !== this.noktalar[this.konum].kat ? ' Hedef ' + this.katAdi(hn.kat) + 'ta.' : '';
      const t = this.adimTalimati();
      return this._sonuc((onEk || 'Rota hesaplandı. ') + ad + ', yaklaşık ' + m + ' metre.' + katBilgi + ' ' + t.metin, t.titresim);
    }
    katAdi(no) {
      const k = (this.h.katlar || []).find(k => k.no === no);
      return k ? k.ad.toLocaleLowerCase('tr-TR') : (no === 0 ? 'zemin kat' : no + '. kat');
    }
    varisMesaji(n) {
      let s = 'Hedefinize ulaştınız. ' + n.ad + '.';
      if (n.kapiYonu != null && this.yon != null) s += ' ' + this.kapiAdi(n) + ' ' + this.tarafSozu(this.donus(this.yon, n.kapiYonu)) + '.';
      if (n.not) s += ' ' + n.not;
      return s;
    }

    etiketOkundu(uidHam) {
      const id = this.etiketCoz(uidHam);
      if (!id) {
        const u = /:\/\/|[?&#]e=|^ID:/i.test(String(uidHam)) ? '' : uidNorm(uidHam);
        return this._sonuc(u ? 'Tanımsız etiket. Kimlik: ' + u.split('').join(' ') : 'Bu etiket haritada tanımlı değil.', 'uyari');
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
          const msg = this.varisMesaji(n) + (this.acilMod ? ' Binadan çıkışa ulaştınız.' : '');
          this.hedef = null; this.rota = []; this.acilMod = false;
          return this._sonuc(msg, 'varis');
        }
        let onEk = '', tit = null;
        const i = this.rota.indexOf(id);
        if (i >= 0) this.rota = this.rota.slice(i);
        else {
          this.rota = this.dijkstra(id, this.hedef);
          onEk = 'Rotadan çıktınız, yeni rota hesaplandı. ';
          tit = 'uyari';
        }
        const t = this.adimTalimati();
        return this._sonuc(onEk + this.konumCumlesi(id) + ' ' + t.metin, tit || t.titresim);
      }
      if (this.bekleyenHedef) {
        const r = this._rotaBaslat(this.bekleyenHedef);
        return this._sonuc(this.konumCumlesi(id) + ' ' + r.mesaj, r.titresim);
      }
      return this._sonuc(this.konumCumlesi(id) + ' Nereye gitmek istersiniz?', 'kisa', true);
    }

    // 1) oda numarası ("HZ 72", "yetmiş iki")  2) en uzun anahtar kelime  3) eşitlikte en yakın
    hedefBul(n) {
      const sayilar = sayilariBul(n);
      if (sayilar.length) {
        const s = this.h.noktalar.filter(p => (p.numaralar || []).some(x => sayilar.includes(x))).map(p => p.id);
        if (s.length) return this.enYakin(s);
      }
      let adaylar = [], enUz = 0;
      for (const p of this.h.noktalar) for (const a of (p.anahtar || [])) {
        const an = normalize(a);
        if (!an || !(' ' + n + ' ').includes(' ' + an)) continue;
        if (an.length > enUz) { enUz = an.length; adaylar = [p.id]; }
        else if (an.length === enUz && !adaylar.includes(p.id)) adaylar.push(p.id);
      }
      return this.enYakin(adaylar);
    }
    hedefListesi() {
      const out = [];
      for (const k of (this.h.katlar || [{ no: 0, ad: 'Zemin Kat' }])) {
        const l = this.h.noktalar.filter(p => p.tip === 'hedef' && p.kat === k.no).map(p => p.ad.replace(/ \(.*\)$/, ''));
        if (l.length) out.push(k.ad + ': ' + l.join(', '));
      }
      return out.join('. ');
    }

    acilCikis(acil = true) {
      if (!this.konum && !acil) return this._sonuc('Konumunuz bilinmiyor. En yakın etiketi okutun.', 'uyari');
      if (!this.konum) return this._sonuc('Acil durum. Konumunuz bilinmiyor. En yakın etiketi okutun, size en yakın çıkışı söyleyeceğim. Gerekirse yüksek sesle yardım isteyin.', 'uyari');
      const cikislar = this.h.noktalar.filter(p => p.cikis).map(p => p.id);
      const c = this.enYakin(cikislar);
      this.bekleyenOnay = null;
      if (c === this.konum) return this._sonuc((acil ? 'Acil durum. ' : '') + 'Bulunduğunuz yer bir çıkış: ' + this.noktalar[c].ad + '. ' + (this.noktalar[c].not || ''), 'uyari');
      this.acilMod = true;
      const r = this._rotaBaslat(c, acil ? 'Acil çıkış rotası. En yakın çıkış: ' : 'En yakın çıkış: ');
      return this._sonuc(r.mesaj, acil ? 'uyari' : r.titresim);
    }

    cevre() {
      if (!this.konum) return this._sonuc('Konumunuz henüz bilinmiyor. En yakın etiketi okutun.', 'uyari');
      const n = this.noktalar[this.konum];
      const parca = [this.konumCumlesi(this.konum)];
      if (n.kapiYonu != null && this.yon != null) parca.push(n.ad.replace(/ \(.*\)$/, '') + ' kapısı ' + this.tarafSozu(this.donus(this.yon, n.kapiYonu)) + '.');
      const yakin = this.komsu[this.konum].map(k => {
        const m = this.noktalar[k.to], adim = Math.max(1, Math.round(k.d / 0.7));
        if (this.yon == null || k.dikey) return m.ad + ', ' + adim + ' adım';
        const d = this.donus(this.yon, this.yonAcisi(this.konum, k.to));
        const yer = { duz: 'ileride', sag: 'sağda', sol: 'solda', geri: 'arkada' }[d];
        return yer + ' ' + m.ad + ', ' + adim + ' adım';
      });
      parca.push('Yakınınızda: ' + yakin.join('; ') + '.');
      if (this.hedef) parca.push('Hedefiniz ' + this.noktalar[this.hedef].ad + ', ' + this.kalanNokta() + ' etiket kaldı.');
      return this._sonuc(parca.join(' '));
    }

    komut(metin) {
      const n = normalize(metin);
      const kelimeler = n.split(' ');
      const varMi = (liste) => liste.some(w => kelimeler.includes(w));
      if (!n) return this._sonuc('Sizi duyamadım. Tekrar deneyin.', 'uyari');

      if (varMi(ACIL) || n.includes('acil cikis') || n.includes('en yakin cikis')) return this.acilCikis();
      if (varMi(['cikis', 'cikmak', 'disari', 'cik'])) return this.acilCikis(false);
      if (this.bekleyenOnay) {
        const bek = this.bekleyenOnay;
        if (varMi(EVET)) { this.bekleyenOnay = null; return this._rotaBaslat(bek); }
        if (varMi(HAYIR) && !this.hedefBul(n)) { this.bekleyenOnay = null; return this._sonuc('Tamam. Gitmek istediğiniz yeri tekrar söyleyin.', null, true); }
        this.bekleyenOnay = null;
      }
      if (n.includes('neredeyim') || n.includes('konumum')) {
        if (!this.konum) return this._sonuc('Konumunuz henüz bilinmiyor. En yakın etiketi okutun.', 'uyari');
        let m = this.konumCumlesi(this.konum);
        if (this.hedef) m += ' Hedefiniz: ' + this.noktalar[this.hedef].ad + ', ' + this.kalanNokta() + ' etiket kaldı.';
        return this._sonuc(m);
      }
      if (n.includes('yakinimda') || n.includes('cevrem') || n.includes('etrafim') || n.includes('ne var')) return this.cevre();
      if (n.includes('tekrar')) return { mesaj: this.sonMesaj || 'Henüz bir talimat yok.', titresim: null, dinle: false };
      if (varMi(['iptal', 'dur', 'bitir'])) { this.hedef = null; this.rota = []; this.bekleyenHedef = null; this.acilMod = false; return this._sonuc('Navigasyon iptal edildi.', 'uyari'); }
      if (n.includes('nereye gidebilirim') || varMi(['hedefler', 'liste', 'yardim'])) {
        return this._sonuc('Gidebileceğiniz yerler. ' + this.hedefListesi() + '. Oda numarasını da söyleyebilirsiniz, örneğin H Z yetmiş iki.', null, true);
      }
      const hedef = this.hedefBul(n);
      if (!hedef) return this._sonuc('Anlayamadım. Örneğin, H Z yetmiş ikiye gitmek istiyorum diyebilirsiniz. Yerleri duymak için hedefler deyin.', 'uyari', true);
      if (this.onayIste) {
        this.bekleyenOnay = hedef;
        return this._sonuc('Hedef: ' + this.noktalar[hedef].ad + '. Onaylıyor musunuz? Evet veya hayır deyin.', null, true);
      }
      return this._rotaBaslat(hedef);
    }
  }

  const api = { NavMotoru, normalize, uidNorm, sayilariBul };
  if (typeof module !== 'undefined' && module.exports) module.exports = api;
  else root.NavCore = api;
})(this);
