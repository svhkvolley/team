// SVHK CONNECT PWA: no authenticated content is cached. Existing push worker remains separate.
const BASE='https://sxbpphkwfncnblxglqbv.supabase.co';
const KEY='eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZSIsInJlZiI6InN4YnBwaGt3Zm5jbmJseGdscWJ2Iiwicm9sZSI6ImFub24iLCJpYXQiOjE3NzY1OTY5MTksImV4cCI6MjA5MjE3MjkxOX0.mYseooPePUfoW1cllP77XLSGTCps4DtpnJt20y1Wcys';
self.addEventListener('install', e=>e.waitUntil(self.skipWaiting()));
self.addEventListener('activate', e=>e.waitUntil(self.clients.claim()));
async function manifest(request){
  const fallback=await fetch(request,{cache:'no-store'});
  try {
    const r=await fetch(BASE+'/rest/v1/connect_site_settings?select=content&id=eq.main',{headers:{apikey:KEY,Authorization:'Bearer '+KEY},cache:'no-store'});
    if(!r.ok)return fallback;
    const c=(await r.json())[0]?.content||{},m=await fallback.clone().json();
    if(typeof c.app_name==='string'&&c.app_name.trim())m.name=c.app_name.slice(0,40);
    if(typeof c.app_short_name==='string'&&c.app_short_name.trim())m.short_name=c.app_short_name.slice(0,16);
    if(typeof c.app_icon_path==='string'&&/^editorial\/gallery\/app-icon-[0-9a-f-]+\.png$/i.test(c.app_icon_path)){
      const src=BASE+'/storage/v1/object/public/connect-public/'+c.app_icon_path;
      m.icons=[{src,sizes:'512x512',type:'image/png',purpose:'any'}];
      if(typeof c.app_icon_path_192==='string'&&/^editorial\/gallery\/app-icon-[0-9a-f-]+\.png$/i.test(c.app_icon_path_192))m.icons.unshift({src:BASE+'/storage/v1/object/public/connect-public/'+c.app_icon_path_192,sizes:'192x192',type:'image/png',purpose:'any'});
      else m.icons.unshift({src:'./icon-192.png',sizes:'192x192',type:'image/png',purpose:'any'});
    }
    return new Response(JSON.stringify(m),{headers:{'Content-Type':'application/manifest+json','Cache-Control':'no-store'}});
  }catch{return fallback;}
}
self.addEventListener('fetch',e=>{
  const u=new URL(e.request.url);
  if(e.request.method==='GET'&&u.origin===self.location.origin&&u.pathname.endsWith('/connect-app.webmanifest'))e.respondWith(manifest(e.request));
});

self.addEventListener('push',e=>{
 const root=new URL('./',self.location.href);
 e.waitUntil((async()=>{
  let data={};try{data=e.data?.json()||{}}catch{};await self.registration.showNotification('SVHK CONNECT',{body:data.test?(data.background?'Dein Push-Hintergrundtest (30 Sekunden).':'Dies ist deine Push-Testnachricht.'):'Es gibt etwas Neues für dich. Öffne SVHK CONNECT.',icon:new URL('icon-192.png',root).href,badge:new URL('icon-192.png',root).href});
  if(self.navigator?.setAppBadge){try{await self.navigator.setAppBadge()}catch{}}
 })());
});
self.addEventListener('notificationclick',e=>{
 e.notification.close();const url=new URL('./connect-app.html?open=notices',self.location.href).href;
 e.waitUntil((async()=>{const list=await self.clients.matchAll({type:'window',includeUncontrolled:true}),client=list.find(c=>new URL(c.url).pathname===new URL(url).pathname);if(client){try{await client.navigate(url)}catch{}return client.focus()}return self.clients.openWindow(url)})());
});
