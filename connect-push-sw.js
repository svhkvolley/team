self.addEventListener('install', e => e.waitUntil(self.skipWaiting()));
self.addEventListener('activate', e => e.waitUntil(self.clients.claim()));
self.addEventListener('push', e => {
  let p = {}; try { p = e.data?.json() || {}; } catch {}
  const root = new URL('./', self.location.href);
  e.waitUntil(self.registration.showNotification('SVHK CONNECT', {
    body: typeof p.body === 'string' ? p.body.slice(0,200) : 'Neue Benachrichtigung',
    icon: new URL('icon-192.png',root).href, badge: new URL('icon-192.png',root).href
  }));
});
self.addEventListener('notificationclick', e => {
  e.notification.close();
  const url = new URL('./connect-integration-v8.html?open=notices', self.location.href).href;
  e.waitUntil((async () => {
    const clients = await self.clients.matchAll({type:'window', includeUncontrolled:true});
    const client = clients.find(c => c.url === url);
    if (client) return client.focus();
    return self.clients.openWindow(url);
  })());
});
