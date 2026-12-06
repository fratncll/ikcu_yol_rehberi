# PATHLY — Görme Engelliler İçin NFC Etiketli Fakülte Navigasyonu

*PATHLY — NFC-tagged indoor voice navigation for visually impaired students (Türkçe / English)*

İzmir Kâtip Çelebi Üniversitesi Mühendislik ve Mimarlık Fakültesi zemin katı için prototip.
Ek donanım yok: duvardaki **NFC etiketlerini telefonun kendisi okur**.

```
NFC etiketi (içinde …/?e=HZ72 bağlantısı)
        │  telefon yaklaştırılır
        ▼
Telefon (web sayfası ya da Flutter uygulaması)
  ├ Bulunduğu yeri söyler
  ├ Sesli hedef seçimi (Türkçe)  →  Dijkstra ile rota
  ├ Bir sonraki etikete kadar sesli tarif (TTS)
  └ Titreşimle yön bildirimi
```

## Klasörler

| Klasör | İçerik |
|---|---|
| `web_uygulama/` | Tarayıcıda çalışan uygulama (PWA). **Bu klasörü internete yükleyin.** |
| `flutter_app/` | Android uygulaması — etiketleri doğrudan okur (APK) |
| `.github/workflows/apk.yml` | APK'yı GitHub'da otomatik derler |
| `harita/` | `harita_uret.py` → `harita.json` (kat planı, etiketler, yollar) |

---

## 1) Etiketler nasıl okunuyor?

Her NFC etiketine o noktanın **bağlantısı** yazılır, örneğin `https://kullaniciadi.github.io/ikcu-yol-rehberi/?e=HZ72`.

| Telefon | Nasıl okunur |
|---|---|
| **iPhone** (XS ve sonrası) | Telefonun üst kısmı etikete yaklaştırılır → ekranın üstünde bildirim çıkar → dokununca sayfa açılır ve "HZ-72 dersliğine ulaştınız…" der. Uygulama gerekmez. |
| **Android + Chrome** | Sayfa açıkken **ETİKET OKUT**'a bir kez dokunulur (ilk seferde NFC izni sorar). Sonra telefon her etikete yaklaştırıldığında **aynı sekmede** okunur ve hemen konuşur. İzin bir kez verildiyse sonraki açılışlarda NFC kendiliğinden açılır. |
| **Android, sayfa kapalıyken** | Telefon bağlantıyı kendisi açar (ekran kilidi açık, NFC açık olmalı). |

**Neden "ekrana dokunun" ekranı var?** Tarayıcılar, kullanıcı ekrana dokunmadan sayfanın konuşmasına izin vermiyor. Sayfa bir etiketle açıldığında tam ekran büyük bir "Dinlemek için ekrana dokunun" düğmesi çıkar. Ekranın neresine dokunulursa dokunulsun mesaj okunur. Android'de sayfa açık ve NFC açıkken bu adım olmaz.

**Rota kaybolmaz:** iPhone her etikette yeni sekme açsa da rota telefonda saklanır (2 saat). Yeni sekme kaldığı yerden devam eder.

> Web NFC yalnızca **Android + Chrome**'da ve sayfa **kendi https adresinden** açıldığında çalışır. claude.ai'deki önizleme sayfasında çalışmaz, o sadece deneme/sunum içindir.

---

## 2) Yayınlama (ücretsiz)

Sayfanın bir https adresi olmalı, etiketlere o adres yazılacak.

**GitHub Pages:**
1. github.com'da yeni bir depo açın, örneğin `ikcu-yol-rehberi` (Public).
2. `web_uygulama/` içindeki şu dosyaları yükleyin: `index.html`, `manifest.webmanifest`, `sw.js`, `ikon.svg`, `ikon-192.png`, `ikon-512.png`.
3. Depo → Settings → Pages → Branch: `main`, klasör: `/ (root)` → Save.
4. Birkaç dakika sonra adres: `https://KULLANICIADI.github.io/ikcu-yol-rehberi/`

**Alternatif:** app.netlify.com/drop adresine `web_uygulama` klasörünü sürükleyip bırakın.

Sayfa çevrimdışı da açılır (service worker), bina içinde internet zayıf olsa da çalışır. Telefonda "Ana ekrana ekle" ile uygulama gibi kurulabilir.

---

## 3) Etiketleri hazırlama

Önerilen etiket: **NTAG213 / NTAG215** sticker (bağlantı için 144 bayt yeterli).

**Android Chrome ile (en kolay):**
1. Yayınladığınız sayfayı açın → aşağıdaki **Etiket hazırlama** kartı.
2. "Sitenin adresi" kutusu otomatik dolar (dolmazsa yazın).
3. Noktayı seçin (ör. "Fakülte Girişi") → **Etikete yaz** → telefonu etikete yaklaştırın → "✓ Yazıldı".
4. İsterseniz "Yazdıktan sonra kilitle"yi işaretleyin. Etiket kalıcı olur, kimse değiştiremez (**geri alınamaz**).

**iPhone ile:** "NFC Tools" uygulaması → Yaz → Kayıt ekle → URL → bağlantıyı yapıştırın → Yaz. Bağlantıyı Etiket hazırlama kartından kopyalayabilirsiniz.

**Yapıştırma:** Etiketleri duvarda **sabit yükseklikte (ör. 110 cm)** ve kapı kasasının **hep aynı tarafına** yapıştırın. Etiketin yanına kabartma işaret (tümsek nokta, Braille) koymak bulmayı çok kolaylaştırır.

### Etiket listesi (5 adet)
`harita/harita_uret.py` başındaki `ETIKETLER` listesi:

| # | Nokta | UID | Bağlantı | Okutunca |
|---|---|---|---|---|
| 1 | Fakülte Ana Girişi (fuaye tarafı) | `53:F9:F9:57:96:00:01` | `?e=GIRIS` | "Fakülte ana girişindesiniz… Önünüzde fuaye, fuayenin solunda da ana koridor var. Nereye gitmek istersiniz?" |
| 2 | HZ-72 Dersliği | `53:DF:F2:57:96:00:01` | `?e=HZ72` | "HZ-72 dersliğine ulaştınız. Şu an HZ-72 dersliğinin kapısındasınız." |
| 3 | HZ-76 | `53:CB:EB:57:96:00:01` | `?e=HZ76` | "HZ-76'ya ulaştınız. Şu an HZ-76'nın kapısındasınız." |
| 4–5 | (belirlenecek) | | | |

UID'si kayıtlı etiket, içine bağlantı yazılmamış olsa da **Android Chrome (Web NFC)** ve **Flutter uygulaması** tarafından tanınır. **iPhone tarayıcısında** okutmak için etikete bağlantının yazılması şart (iPhone sadece bağlantıyı açar).

Yeni etiket eklemek: noktanın kimliğini `ETIKETLER`'e ekleyin → `python3 harita/harita_uret.py` → `python3 web_uygulama/olustur.py` → `harita.json`'u `flutter_app/assets/`'e kopyalayın → siteyi yeniden yükleyin (`sw.js` içindeki `SURUM`'ü artırın).

Etiketsiz noktalar haritada **ara nokta** olarak kalır. Rota onlardan geçer, uygulama bir sonraki etikete kadar olan yolu tek talimatta söyler: *"Fuayenin içine doğru düz ilerleyin, yaklaşık 18 adım. Sonra sola dönün… HZ-72 Dersliği kapısındaki etiketi okutun."*

---

## Dil desteği / Language support
- **Türkçe** ve **English**: ekran yazıları, sesli okuma (TTS), ses tanıma ve bütün yol tarifleri birlikte değişir.
- İlk açılışta telefonun diline göre seçilir; tercih kaydedilir.
- Değiştirmek için: **Ayarlar (⚙) → Dil / Language** (web'de üstteki 🌐 düğmesi) ya da KONUŞ'a basıp **"English"** / **"Türkçe"** demek.
- İngilizce komutlar: "take me to H Z seventy two", "conference hall", "restroom", "where am I", "what is around me", "repeat", "destinations", "emergency", "way out", "cancel", "yes / no".
- Harita metinlerinin İngilizcesi `harita_uret.py` içindeki `EN_NOKTA`, `EN_TARIF`, `EN_UYARI` sözlüklerinde. Yeni nokta eklerken İngilizcesini de eklemek gerekir (eksikse betik uyarır).
- İngilizce ses tanıma için telefonda Google ses hizmetlerinde İngilizce dil paketi bulunmalı.

## 4) Ekran ve komutlar

- Ortada iki büyük düğme: solda **ETİKET OKUT**, sağda **KONUŞ**.
- Altta **TEKRAR, NEREDEYİM, ÇEVREM, ACİL ÇIKIŞ** ve geniş **DURDUR**.
- **Önce söyle:** her düğme ilk dokunuşta adını okur, ikinci dokunuşta çalışır. DURDUR konuşmayı soru sormadan susturur.
- Lacivert zemin + turkuaz vurgu; açık tema seçeneği.

| Söylenen | Ne olur |
|---|---|
| "HZ yetmiş ikiye gitmek istiyorum", "72", "konferans salonu" | Hedefi bulur, onay sorar |
| "Evet" / "Hayır" | Rotayı başlatır / yeniden sorar |
| "Neredeyim" | Son okunan etiketi söyler |
| "Yakınımda ne var" | Kapının tarafı + yakındaki yerler |
| "Tekrar" | Son talimatı tekrarlar |
| "Hedefler" | Gidilebilecek yerleri sayar |
| "Acil", "yangın", "deprem" | En yakın çıkışa onaysız rota |
| "Çıkış nerede" | En yakın çıkışa rota |
| "İptal", "dur" | Navigasyonu bitirir |

Titreşim: 1 kısa = düz / etiket okundu · 2 kısa = sağa · 3 kısa = sola · 1 uzun = uyarı · uzun-kısa-uzun = varış.

---

## 5) Harita — zemin kat

`harita_uret.py`, fakültenin zemin kat krokisinden üretildi. Bina kemer şeklinde, tek kavisli koridor HZ-68'den (batı) HZ-81'e (doğu) uzanıyor.

| Bölüm | Noktalar |
|---|---|
| Ana (genel) giriş | Ana Giriş (fuaye tarafı) → Fuaye (HZ-82) → Fuaye Kavşağı |
| Avlu girişi | Avlu Girişi (iç avlu, ortada) → Avlu Girişi Holü → Orta Merdiven önü |
| İç halka | HZ-70, HZ-72, HZ-75, HZ-76, HZ-77, Doğu Tuvaletleri (HZ-78/79/80) |
| Dış halka | HZ-69 Konferans Salonu, HZ-71, Batı Tuvaletleri (HZ-73/74) |
| Uçlar | HZ-68 (batı), HZ-81 (doğu) |
| Merdiven / asansör | Batı, Kuzeybatı, Orta, Doğu, Avlu merdivenleri; Asansör |
| Çıkışlar | Ana Giriş, Avlu Girişi, Batı/Avlu/Doğu merdivenleri |

**Binada kontrol edilecekler:** ölçek ve adım sayıları (`R_KORIDOR`), HZ-73/74 ve 78–80'in tuvalet olduğu, hangi merdivenlerin acil çıkış olduğu, HZ-68/71/76/81'in kullanımı.

---

## 6) Android uygulaması (APK) — doğrudan NFC okuma

Uygulama etiketleri telefonun NFC'siyle **doğrudan** okur: bağlantı yazmaya, tarayıcıya, "ekrana dokunun" adımına gerek yok.

- **Uygulama açıkken:** telefon etikete yaklaştırılınca hemen konuşur.
- **Uygulama kapalıyken / arka plandayken:** etikete dokununca Android uygulamayı kendisi açar ve tanıtımı atlayıp doğrudan "Fakülte ana girişindesiniz…" der.
- Etiketler UID'leriyle tanınır (`harita_uret.py` → `ETIKETLER`). Etikete bağlantı yazılmışsa o da okunur.

### APK'yı bilgisayarda Flutter kurmadan almak (GitHub Actions)
Projede `.github/workflows/apk.yml` hazır. GitHub'ın sunucuları APK'yı ücretsiz derler:
1. github.com'da yeni depo açın (ör. `ikcu-yol-rehberi`), bu zip'in **içindekileri** depoya yükleyin (`.github` klasörü dahil).
2. Depo → **Actions** sekmesi → "APK derle" → **Run workflow** (her yüklemede kendiliğinden de çalışır).
3. ~5–8 dakika sonra çalıştırmaya tıklayın → **Artifacts** → `IKCU-Yol-Rehberi-APK` indirin → içindeki `app-release.apk`'yı telefona atın.
4. Telefonda "Bilinmeyen kaynaklardan yükleme"ye izin verip kurun.

Derleme hata verirse Actions'taki kırmızı adımın çıktısını kopyalayıp gönderin.

### Bilgisayarda derlemek isterseniz
```bash
cd flutter_app
flutter create --org tr.edu.ikcu --project-name kcu_navigasyon --platforms android .
flutter pub get
flutter build apk --release      # build/app/outputs/flutter-apk/app-release.apk
```
`--org tr.edu.ikcu` önemli: etiketle uygulamayı açan `MainActivity.kt` bu pakette.

Not: Uygulama kapalıyken açılma özelliği ISO 14443-4 etiketlerinde çalışır. Banka kartı da aynı teknolojiyi kullandığı için kart telefona yaklaşırsa uygulama açılmayı teklif edebilir.

### iPhone
iPhone uygulaması için Mac + Xcode + ücretli Apple Developer hesabı gerekir. `ios/Runner/Info.plist`'e `NFCReaderUsageDescription`, `NSMicrophoneUsageDescription`, `NSSpeechRecognitionUsageDescription` ekleyin. Xcode'da "Near Field Communication Tag Reading" yetkisini açın. Fakültedeki ISO 14443-4 etiketler için `com.apple.developer.nfc.readersession.iso7816.select-identifiers` listesine `D2760000850101` ekleyin. iPhone'da şimdilik web sürümü + bağlantılı etiket daha pratik.

## Sınırlar
- Konum yalnızca etiket okutulunca güncellenir; sürekli takip yok.
- Engel algılama yok. **Beyaz bastonun yerine geçmez.**
- Testler kontrollü ortamda, bilgilendirilmiş katılımla yapılmalıdır.
