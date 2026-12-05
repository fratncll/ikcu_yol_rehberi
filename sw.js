// Çevrimdışı çalışma: bina içinde internet zayıf olsa da sayfa açılsın.
// Sayfayı güncelleyince SURUM'ü artırın.
const SURUM = 'ikcu-yol-v1';
const DOSYALAR = ['./', './index.html', './manifest.webmanifest', './ikon.svg', './ikon-192.png', './ikon-512.png'];
self.addEventListener('install', e => { e.waitUntil(caches.open(SURUM).then(c => c.addAll(DOSYALAR))); self.skipWaiting(); });
self.addEventListener('activate', e => {
  e.waitUntil(caches.keys().then(k => Promise.all(k.filter(x => x !== SURUM).map(x => caches.delete(x)))));
  self.clients.claim();
});
self.addEventListener('fetch', e => {
  if (e.request.method !== 'GET') return;
  const url = new URL(e.request.url);
  if (url.origin !== location.origin) return;
  // ?e=HZ72 gibi etiket bağlantıları da aynı sayfayı açar
  const anahtar = url.pathname.endsWith('/') ? './' : e.request;
  e.respondWith(
    fetch(e.request).then(r => { const k = r.clone(); caches.open(SURUM).then(c => c.put(anahtar, k)); return r; })
      .catch(() => caches.match(anahtar, { ignoreSearch: true }).then(r => r || caches.match('./index.html')))
  );
});
