"""web_uygulama/index.html dosyasını üretir: sablon.html + nav_core.js + ../harita/harita.json
Kullanım:  python3 olustur.py   (haritayı değiştirdikten sonra tekrar çalıştırın)"""
import json, pathlib
k = pathlib.Path(__file__).parent
s = (k / 'sablon.html').read_text(encoding='utf-8')
core = (k / 'nav_core.js').read_text(encoding='utf-8')
h = json.dumps(json.load(open(k.parent / 'harita' / 'harita.json', encoding='utf-8')), ensure_ascii=False)
(k / 'index.html').write_text(s.replace('/*NAV_CORE*/', core).replace('/*HARITA*/', h), encoding='utf-8')
print('index.html hazır')
