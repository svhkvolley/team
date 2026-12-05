// Preserve the existing registration scope and subscriptions. Never show private text on the lock screen.
self.addEventListener('install',e=>e.waitUntil(self.skipWaiting()));
self.addEventListener('activate',e=>e.waitUntil(self.clients.claim()));
self.addEventListener('push',e=>{
 const root=new URL('./',self.location.href);
 e.waitUntil((async()=>{
  let data={};try{data=e.data?.json()||{}}catch{};await self.registration.showNotification('SVHK CONNECT',{body:data.test?'Dies ist deine Push-Testnachricht.':'Es gibt etwas Neues für dich. Öffne SVHK CONNECT.',icon:new URL('icon-192.png',root).href,badge:new URL('icon-192.png',root).href});
  if(self.navigator?.setAppBadge){try{await self.navigator.setAppBadge()}catch{}}
 })());
});
self.addEventListener('notificationclick',e=>{
 e.notification.close();const url=new URL('./connect-app.html?open=notices',self.location.href).href;
 e.waitUntil((async()=>{const list=await self.clients.matchAll({type:'window',includeUncontrolled:true}),client=list.find(c=>new URL(c.url).pathname===new URL(url).pathname);if(client){try{await client.navigate(url)}catch{}return client.focus()}return self.clients.openWindow(url)})());
});
