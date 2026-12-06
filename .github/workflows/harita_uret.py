"""
İKÇÜ Mühendislik ve Mimarlık Fakültesi zemin kat krokisinden harita.json üretir.
Bina kemer (yay) şeklinde: merkez = iç avlunun ortası. Açılar krokide yukarı = 0°,
saat yönünde artar (sağ kanat +, sol kanat −). Yarıçaplar metre (kroki ölçeği tahmini).
Gerçek ölçüm yapınca R_KORIDOR ve açıları güncelleyip:  python3 harita_uret.py
"""
import json, math

R_KORIDOR = 50.0          # koridor orta çizgisi
R_IC_IC, R_IC_DIS = 37.0, 47.3     # iç halka odalar (avlu tarafı)
R_DIS_IC, R_DIS_DIS = 52.6, 61.5   # dış halka odalar
ETIKET_ON = "04A1B2C3D4"

def xy(theta, r):
    t = math.radians(theta)
    return round(r * math.sin(t), 2), round(r * math.cos(t), 2)

noktalar, yollar, n_etiket = [], [], [0]

# ---- NFC ETİKETLERİ ----
# Sadece buradaki noktalara etiket yapıştırılır. Diğer noktalar rota hesabı için haritada
# durur ama okutulmaz; uygulama talimatları bir sonraki etikete kadar birleştirip söyler.
# Her etikete  <site adresi>/?e=<NOKTA_ID>  bağlantısı yazılır (uygulamadaki "Etiket yaz" ile).
# UID yazmak İSTEĞE BAĞLI: bağlantı yazılmamış boş bir etiket de UID'siyle tanınsın diye.
ETIKETLER = {
    "GIRIS": "53:F9:F9:57:96:00:01",   # 1) Fakülte ana girişi (fuaye tarafı)  -> ?e=GIRIS
    "HZ72":  "53:DF:F2:57:96:00:01",   # 2) HZ-72 dersliği kapısı               -> ?e=HZ72
    "HZ76":  "53:CB:EB:57:96:00:01",   # 3) HZ-76 kapısı                        -> ?e=HZ76
    # 3) ...
    # 4) ...
    # 5) ...
}

def etiket():
    n_etiket[0] += 1
    return f"{ETIKET_ON}{n_etiket[0]:04d}"

def nokta(id, ad, theta, r=R_KORIDOR, tip="hedef", konum=None, anahtar=(), kapi=None,
          numara=None, not_="", cikis=False):
    x, y = xy(theta, r)
    d = {"id": id, "ad": ad, "konumMetni": konum or f"{ad} önündesiniz.", "tip": tip, "kat": 0,
         "x": x, "y": y, "aci": theta, "etiket": ETIKETLER.get(id, ""), "anahtar": list(anahtar)}
    if id in ETIKETLER: d["nfc"] = True
    if numara: d["numaralar"] = numara if isinstance(numara, list) else [numara]
    if kapi == "ic":   d["kapiYonu"] = round((theta + 180) % 360, 1)   # avlu tarafı
    elif kapi == "dis": d["kapiYonu"] = round(theta % 360, 1)          # dış cephe tarafı
    elif isinstance(kapi, (int, float)): d["kapiYonu"] = round(kapi % 360, 1)
    if not_: d["not"] = not_
    if cikis: d["cikis"] = True
    noktalar.append(d)
    return id

def hz(no, theta, kapi, ad=None, ek_anahtar=(), not_=""):
    ad = ad or f"HZ-{no} Dersliği"
    anahtar = list(ek_anahtar)  # numarayla arama motorda: "HZ 72", "72", "yetmiş iki"
    return nokta(f"HZ{no}", ad, theta, kapi=kapi, numara=str(no), anahtar=anahtar,
                 konum=f"{ad.replace(' Dersliği', ' dersliğinin').replace(' Odası', ' odasının')} önündesiniz." if "Dersliği" in ad or "Odası" in ad else f"{ad} önündesiniz.",
                 not_=not_)

# ---------------- Koridor boyunca sıralı noktalar (batı → doğu) ----------------
kor = [
    hz(68, -77, -167, ad="HZ-68 Odası", not_="Koridorun batı ucundaki oda."),
    nokta("BATI_MERDIVEN", "Batı Merdiveni", -72, tip="merdiven", kapi="ic", cikis=True,
          konum="Batı merdiveninin önündesiniz. Burası aynı zamanda batı çıkışı.",
          anahtar=["bati merdiven", "bati cikis", "sol merdiven"],
          not_="Merdiven avlu tarafında. Tırabzanı takip edin."),
    hz(69, -61, "dis", ad="HZ-69 Konferans Salonu",
       ek_anahtar=["konferans salonu", "konferans", "seminer", "salon", "toplanti"],
       not_="Salon girişi çift kanatlı kapıdır."),
    hz(70, -56, "ic"),
    hz(71, -44, "dis", ad="HZ-71 Odası"),
    nokta("HZ72", "HZ-72 Dersliği", -36, kapi="ic", numara="72",
          konum="HZ-72 dersliğine ulaştınız. Şu an HZ-72 dersliğinin kapısındasınız.",
          anahtar=["derslik 72"]),
    nokta("WC_BATI", "Batı Tuvaletleri (HZ-73 ve HZ-74)", -31, kapi="dis",
          konum="Batı tuvaletlerinin önündesiniz.",
          anahtar=["tuvalet", "wc", "lavabo", "banyo"], numara=["73", "74"],
          not_="HZ-73 ve HZ-74 tuvalet bölümleri."),
    nokta("KB_MERDIVEN", "Kuzeybatı Merdiveni", -26, tip="merdiven", kapi="dis",
          konum="Kuzeybatı merdiveninin önündesiniz. Bu merdiven üst katlara çıkar.",
          anahtar=["kuzeybati merdiven", "ust kat merdiven"]),
    hz(75, -14, "ic"),
    nokta("ORTA_MERDIVEN", "Orta Merdiven", 0, tip="merdiven", kapi="dis",
          konum="Orta merdivenin önündesiniz, binanın ortasındasınız. Koridor buradan sağa ve sola ayrılıyor.",
          anahtar=["orta merdiven", "merdiven", "ust kat", "yukari", "orta"],
          not_="Merdiven avlu girişinin tam karşısında, dış cephe tarafında. Üst katlara çıkar."),
    nokta("HZ76", "HZ-76", 12, kapi="ic", numara="76",
          konum="HZ-76'ya ulaştınız. Şu an HZ-76'nın kapısındasınız.",
          anahtar=["oda 76"]),
    nokta("AVLU_CIKIS", "Avlu Merdiveni (Çıkış)", 30, tip="merdiven", kapi="ic", cikis=True,
          konum="Avluya inen merdivenin önündesiniz. Buradan avluya çıkılır.",
          anahtar=["avlu", "bahce", "avlu cikis"],
          not_="Merdiven aşağı, avluya iner. Tırabzanı takip edin."),
    nokta("FUAYE_KAVSAK", "Fuaye Kavşağı", 38, tip="kavsak",
          konum="Fuaye kavşağındasınız. Koridor sağa ve sola ayrılıyor.",
          anahtar=["fuaye kavsak", "kavsak"]),
    hz(77, 47, "ic"),
    nokta("WC_DOGU", "Doğu Tuvaletleri (HZ-78, 79, 80)", 60, kapi="ic",
          konum="Doğu tuvaletlerinin önündesiniz.",
          anahtar=["tuvalet", "wc", "lavabo", "banyo"], numara=["78", "79", "80"],
          not_="HZ-78, HZ-79 ve HZ-80 tuvalet bölümleri."),
    nokta("DOGU_MERDIVEN", "Doğu Merdiveni", 67, tip="merdiven", kapi="ic", cikis=True,
          konum="Doğu merdiveninin önündesiniz. Burası aynı zamanda doğu çıkışı.",
          anahtar=["dogu merdiven", "dogu cikis", "sag merdiven"]),
    hz(81, 75, 165, ad="HZ-81 Odası", not_="Koridorun doğu ucundaki oda."),
]

# ---------------- Fuaye, giriş, asansör ----------------
nokta("FUAYE", "Fuaye (HZ-82)", 42, r=60, tip="hedef", numara="82",
      konum="Fuayedesiniz. Geniş bir alan, aralarda kolonlar var.",
      anahtar=["fuaye", "hol", "lobi", "hz 82", "giris holu", "bekleme"],
      not_="Geniş alan. Kolonlar arasında dikkatli ilerleyin.")
nokta("AVLU_GIRIS", "Avlu Girişi", 0, r=31, tip="giris", cikis=True,
      konum="Avlu girişindesiniz. İç avlu tarafındasınız, orta merdiven tam karşınızda.",
      anahtar=["avlu girisi", "orta giris", "ic avlu", "avlu kapisi"],
      not_="Avlu giriş kapısı burada, iç avluya açılıyor.")
nokta("GIRIS", "Ana Giriş", 52, r=66, tip="giris", cikis=True,
      konum="Fakülte ana girişindesiniz. İzmir Kâtip Çelebi Üniversitesi Mühendislik ve Mimarlık Fakültesi, zemin kat. Önünüzde fuaye, fuayenin solunda da ana koridor var.",
      anahtar=["ana giris", "genel giris", "giris", "fuaye girisi", "dis kapi", "kapi"],
      not_="Fakültenin ana giriş kapısı burada.")
nokta("GIRIS_HOLU", "Avlu Girişi Holü", 0, r=42, tip="kontrol",
      konum="Avlu girişi holündesiniz. Düz devam ederseniz ana koridora ve orta merdivene çıkarsınız.",
      anahtar=["giris holu"])
nokta("ASANSOR", "Asansör", 19, r=59, tip="asansor", kapi="dis",
      konum="Asansörün önündesiniz.",
      anahtar=["asansor"],
      not_="Çağırma butonu kapının sağında. Üst kat haritası eklenince rota katlar arasında devam edecek.")

def tarif(a, b):
    """Koridor üzerindeki iki nokta arası söz: hangi yöne doğru gidildiği."""
    A = next(n for n in noktalar if n["id"] == a); B = next(n for n in noktalar if n["id"] == b)
    artan = B["aci"] > A["aci"]
    if max(A["aci"], B["aci"]) <= 0:      # batı kanadı
        return "orta merdivene doğru koridor boyunca" if artan else "batı kanadına doğru koridor boyunca"
    if max(A["aci"], B["aci"]) <= 38:     # orta ile fuaye arası
        return "fuaye yönünde koridor boyunca" if artan else "orta merdivene doğru koridor boyunca"
    return "doğu ucuna doğru koridor boyunca" if artan else "fuaye yönünde koridor boyunca"

for a, b in zip(kor, kor[1:]):
    y = {"a": a, "b": b, "tarif": tarif(a, b), "tarifGeri": tarif(b, a)}
    yollar.append(y)

yollar += [
    {"a": "FUAYE_KAVSAK", "b": "FUAYE", "tarif": "fuayeye doğru", "tarifGeri": "koridora doğru"},
    {"a": "FUAYE", "b": "GIRIS", "tarif": "ana giriş kapısına doğru", "tarifGeri": "fuayenin içine doğru",
     "uyari": "Fuayede kolonlar var, dikkatli ilerleyin."},
    {"a": "AVLU_GIRIS", "b": "GIRIS_HOLU", "tarif": "binanın içine, giriş holüne doğru", "tarifGeri": "iç avluya, avlu giriş kapısına doğru"},
    {"a": "GIRIS_HOLU", "b": "ORTA_MERDIVEN", "tarif": "ana koridora, orta merdivene doğru", "tarifGeri": "giriş holüne, iç avlu tarafına doğru"},
    {"a": "FUAYE", "b": "ASANSOR", "tarif": "asansöre doğru fuayenin içinden", "tarifGeri": "fuayeye doğru"},
    {"a": "HZ76", "b": "ASANSOR", "tarif": "cam cepheye doğru, asansöre", "tarifGeri": "koridora doğru"},
]


# ---------------- İngilizce metinler (PATHLY English) ----------------
# id: (ad, konumMetni, not, ek anahtar kelimeler)
EN_NOKTA = {
    "HZ68": ("Room HZ-68", "You are in front of room HZ-68.", "The room at the west end of the corridor.", ["room 68"]),
    "BATI_MERDIVEN": ("West Stairs", "You are in front of the west stairs. This is also the west exit.", "The stairs are on the courtyard side. Follow the handrail.", ["west stairs", "west exit"]),
    "HZ69": ("HZ-69 Conference Hall", "You are in front of the HZ-69 conference hall.", "The hall has a double door.", ["conference hall", "conference room", "conference", "seminar", "auditorium", "meeting"]),
    "HZ70": ("Classroom HZ-70", "You are in front of classroom HZ-70.", "", ["classroom 70"]),
    "HZ71": ("Room HZ-71", "You are in front of room HZ-71.", "", ["room 71"]),
    "HZ72": ("Classroom HZ-72", "You have reached classroom HZ-72. You are now at the door of classroom HZ-72.", "", ["classroom 72"]),
    "WC_BATI": ("West Restrooms (HZ-73 and HZ-74)", "You are in front of the west restrooms.", "Restroom sections HZ-73 and HZ-74.", ["restroom", "toilet", "bathroom", "wc", "washroom", "lavatory"]),
    "KB_MERDIVEN": ("Northwest Stairs", "You are in front of the northwest stairs. These stairs go to the upper floors.", "", ["northwest stairs"]),
    "HZ75": ("Classroom HZ-75", "You are in front of classroom HZ-75.", "", ["classroom 75"]),
    "ORTA_MERDIVEN": ("Central Stairs", "You are in front of the central stairs, in the middle of the building. The corridor splits left and right here.", "The stairs are directly opposite the courtyard entrance, on the outer side. They go to the upper floors.", ["central stairs", "middle stairs", "stairs", "upstairs", "upper floor"]),
    "HZ76": ("HZ-76", "You have reached HZ-76. You are now at the door of HZ-76.", "", ["room 76"]),
    "AVLU_CIKIS": ("Courtyard Stairs (Exit)", "You are in front of the stairs down to the courtyard. You can exit to the courtyard here.", "The stairs go down to the courtyard. Follow the handrail.", ["courtyard stairs", "garden"]),
    "FUAYE_KAVSAK": ("Foyer Junction", "You are at the foyer junction. The corridor splits left and right.", "", ["foyer junction", "junction"]),
    "HZ77": ("Classroom HZ-77", "You are in front of classroom HZ-77.", "", ["classroom 77"]),
    "WC_DOGU": ("East Restrooms (HZ-78, 79, 80)", "You are in front of the east restrooms.", "Restroom sections HZ-78, HZ-79 and HZ-80.", ["restroom", "toilet", "bathroom", "wc", "washroom", "lavatory"]),
    "DOGU_MERDIVEN": ("East Stairs", "You are in front of the east stairs. This is also the east exit.", "", ["east stairs", "east exit"]),
    "HZ81": ("Room HZ-81", "You are in front of room HZ-81.", "The room at the east end of the corridor.", ["room 81"]),
    "FUAYE": ("Foyer (HZ-82)", "You are in the foyer. It is a wide area with columns.", "Wide area. Walk carefully between the columns.", ["foyer", "lobby", "hall", "waiting area"]),
    "AVLU_GIRIS": ("Courtyard Entrance", "You are at the courtyard entrance, on the inner courtyard side. The central stairs are straight ahead.", "The courtyard entrance door is here, opening to the inner courtyard.", ["courtyard entrance", "courtyard", "middle entrance"]),
    "GIRIS": ("Main Entrance", "You are at the main entrance of the faculty. Izmir Katip Celebi University, Faculty of Engineering and Architecture, ground floor. The foyer is in front of you, and the main corridor is to the left of the foyer.", "The main entrance door of the faculty is here.", ["main entrance", "entrance", "front door", "door"]),
    "GIRIS_HOLU": ("Courtyard Entrance Hall", "You are in the courtyard entrance hall. Go straight ahead to reach the main corridor and the central stairs.", "", ["entrance hall"]),
    "ASANSOR": ("Elevator", "You are in front of the elevator.", "The call button is to the right of the door. Routes will continue between floors once the upper floor map is added.", ["elevator", "lift"]),
}
EN_TARIF = {
    "orta merdivene doğru koridor boyunca": "along the corridor towards the central stairs",
    "batı kanadına doğru koridor boyunca": "along the corridor towards the west wing",
    "fuaye yönünde koridor boyunca": "along the corridor towards the foyer",
    "doğu ucuna doğru koridor boyunca": "along the corridor towards the east end",
    "fuayeye doğru": "towards the foyer",
    "koridora doğru": "towards the corridor",
    "ana giriş kapısına doğru": "towards the main entrance door",
    "fuayenin içine doğru": "into the foyer",
    "binanın içine, giriş holüne doğru": "into the building, towards the entrance hall",
    "iç avluya, avlu giriş kapısına doğru": "out to the courtyard entrance door",
    "ana koridora, orta merdivene doğru": "to the main corridor, towards the central stairs",
    "giriş holüne, iç avlu tarafına doğru": "to the entrance hall, towards the courtyard side",
    "asansöre doğru fuayenin içinden": "through the foyer towards the elevator",
    "cam cepheye doğru, asansöre": "towards the glass facade, to the elevator",
}
EN_UYARI = {"Fuayede kolonlar var, dikkatli ilerleyin.": "There are columns in the foyer, walk carefully."}

for n in noktalar:
    e = EN_NOKTA.get(n["id"])
    if not e: raise SystemExit("İngilizce metin eksik: " + n["id"])
    n["ad_en"], n["konumMetni_en"] = e[0], e[1]
    if e[2]: n["not_en"] = e[2]
    n["anahtar_en"] = e[3]
for y in yollar:
    for k in ("tarif", "tarifGeri"):
        if y.get(k):
            if y[k] not in EN_TARIF: raise SystemExit("İngilizce tarif eksik: " + y[k])
            y[k + "_en"] = EN_TARIF[y[k]]
    if y.get("uyari"): y["uyari_en"] = EN_UYARI[y["uyari"]]

# ---------------- Simülatör çizimi: halka dilimleri (açı1, açı2, r1, r2) ----------------
cizim = {
    "merkez": [0, 0],
    "odalar": [
        # iç halka (avlu tarafı)
        {"ad": "B.Merd", "a": [-79, -70], "r": [R_IC_IC, R_IC_DIS], "tur": "merdiven"},
        {"ad": "HZ-70", "a": [-70, -46.5], "r": [R_IC_IC, R_IC_DIS], "tur": "derslik", "id": "HZ70"},
        {"ad": "HZ-72", "a": [-46.5, -24.6], "r": [R_IC_IC, R_IC_DIS], "tur": "derslik", "id": "HZ72"},
        {"ad": "HZ-75", "a": [-24.6, -2.6], "r": [R_IC_IC, R_IC_DIS], "tur": "derslik", "id": "HZ75"},
        {"ad": "Hol", "a": [-2.6, 5], "r": [R_IC_IC, R_IC_DIS], "tur": "fuaye", "id": "GIRIS_HOLU"},
        {"ad": "Orta Merd.", "a": [-3.5, 3.5], "r": [R_DIS_IC, R_DIS_IC + 7], "tur": "merdiven", "id": "ORTA_MERDIVEN"},
        {"ad": "HZ-76", "a": [5, 25], "r": [R_IC_IC, R_IC_DIS], "tur": "oda", "id": "HZ76"},
        {"ad": "Avlu ↓", "a": [25, 33], "r": [R_IC_IC - 9, R_IC_DIS], "tur": "merdiven"},
        {"ad": "HZ-77", "a": [33, 57.6], "r": [R_IC_IC, R_IC_DIS], "tur": "derslik", "id": "HZ77"},
        {"ad": "WC", "a": [57.6, 66], "r": [R_IC_IC, R_IC_DIS], "tur": "wc", "id": "WC_DOGU"},
        {"ad": "D.Merd", "a": [66, 73], "r": [R_IC_IC, R_IC_DIS], "tur": "merdiven"},
        # uçlar
        {"ad": "HZ-68", "a": [-84, -79], "r": [R_IC_IC, R_DIS_DIS], "tur": "oda", "id": "HZ68"},
        {"ad": "HZ-81", "a": [73, 82], "r": [R_IC_IC + 4, R_DIS_DIS - 4], "tur": "oda", "id": "HZ81"},
        # dış halka
        {"ad": "HZ-69 Konferans", "a": [-75, -51], "r": [R_DIS_IC, R_DIS_DIS], "tur": "derslik", "id": "HZ69"},
        {"ad": "HZ-71", "a": [-51, -35.5], "r": [R_DIS_IC, R_DIS_DIS], "tur": "oda", "id": "HZ71"},
        {"ad": "WC", "a": [-35.5, -28], "r": [R_DIS_IC, R_DIS_DIS], "tur": "wc", "id": "WC_BATI"},
        {"ad": "Merd.", "a": [-28, -22], "r": [R_DIS_IC, R_DIS_DIS + 5], "tur": "merdiven"},
        {"ad": "Asn.", "a": [17, 21.5], "r": [56.5, 62], "tur": "asansor", "id": "ASANSOR"},
        {"ad": "Fuaye (HZ-82)", "a": [27, 52], "r": [R_DIS_IC, 72], "tur": "fuaye", "id": "FUAYE"},
    ],
    "koridor": {"a": [-79, 73], "r": [R_IC_DIS, R_DIS_IC]},
    "camCephe": [{"a": [-22, -3.5], "r": R_DIS_IC}, {"a": [3.5, 27], "r": R_DIS_IC}],
}

giris = next(n for n in noktalar if n["id"] == "GIRIS"); fuaye = next(n for n in noktalar if n["id"] == "FUAYE")
bas_yon = (math.degrees(math.atan2(fuaye["x"] - giris["x"], fuaye["y"] - giris["y"])) + 360) % 360

def yon(a, b):
    A = next(n for n in noktalar if n["id"] == a); B = next(n for n in noktalar if n["id"] == b)
    return round((math.degrees(math.atan2(B["x"] - A["x"], B["y"] - A["y"])) + 360) % 360, 1)
for n in noktalar:
    if n["id"] == "GIRIS": n["girisYonu"] = yon("GIRIS", "FUAYE")
    if n["id"] == "AVLU_GIRIS": n["girisYonu"] = yon("AVLU_GIRIS", "GIRIS_HOLU")

harita = {
    "bina": "İzmir Kâtip Çelebi Üniversitesi - Mühendislik ve Mimarlık Fakültesi",
    "kaynak": "Zemin kat planı (Ground Level Floor Plan) krokisinden",
    "aciklama": ("Koordinatlar metre, merkez = iç avlunun ortası, +y = krokide yukarı. "
                 "Ölçek krokiden tahmin edildi; gerçek ölçümle harita_uret.py içindeki R_KORIDOR ve açıları güncelleyin. "
                 "kapiYonu = kapıdan odaya bakış yönü (0 yukarı, 90 sağ); varışta 'kapı sağınızda/solunuzda' bundan hesaplanır. "
                 "cikis: true = acil çıkış rotasında kullanılan noktalar. nfc: true = bu noktada NFC etiketi var (etikete ?e=ID bağlantısı yazılır); 'etiket' = isteğe bağlı UID."),
    "katlar": [{"no": 0, "ad": "Zemin Kat", "ad_en": "Ground Floor"}],
    "baslangicYonu": round(bas_yon, 1),
    "noktalar": noktalar,
    "yollar": yollar,
    "cizim": cizim,
}
json.dump(harita, open("harita.json", "w", encoding="utf-8"), ensure_ascii=False, indent=2)
print(len(noktalar), "nokta,", len(yollar), "yol, başlangıç yönü", round(bas_yon))
