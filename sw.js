// Kulloftet arts service worker.
// Network-only on purpose: the app always loads the latest version from GitHub Pages,
// so updates show up right away. It exists so phones treat the site as an installable app.
self.addEventListener('install', () => self.skipWaiting());
self.addEventListener('activate', (e) => e.waitUntil(self.clients.claim()));
self.addEventListener('fetch', () => {});
