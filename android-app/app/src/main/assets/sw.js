const CACHE='ulm-puzzle-v10';
const ASSETS=['/index.html','/manifest.webmanifest','/icon.svg','/multiplayer.html','/features.js','/cloud-features.js','/modes.js','/ultimate-platform.js'];
self.addEventListener('install',event=>event.waitUntil(caches.open(CACHE).then(cache=>cache.addAll(ASSETS)).then(()=>self.skipWaiting())));
self.addEventListener('activate',event=>event.waitUntil(caches.keys().then(keys=>Promise.all(keys.filter(key=>key!==CACHE).map(key=>caches.delete(key)))).then(()=>self.clients.claim())));
self.addEventListener('fetch',event=>{
  if(event.request.method!=='GET')return;
  const url=new URL(event.request.url);
  if(url.origin!==self.location.origin)return;
  if(event.request.mode==='navigate'){
    event.respondWith(fetch(event.request).then(response=>{
      if(response.ok)caches.open(CACHE).then(cache=>cache.put('/',response.clone()));
      return response;
    }).catch(async()=> (await caches.match('/')) || caches.match('/index.html')));
    return;
  }
  if(event.request.destination==='script'||url.pathname.endsWith('.js')){
    event.respondWith(fetch(event.request).then(response=>{
      if(response.ok)caches.open(CACHE).then(cache=>cache.put(event.request,response.clone()));
      return response.ok?response:(caches.match(event.request).then(cached=>cached||response));
    }).catch(async()=> (await caches.match(event.request)) || caches.match('/')));
    return;
  }
  event.respondWith(caches.match(event.request).then(cached=>cached||fetch(event.request).then(response=>{
    if(response.ok){const copy=response.clone();caches.open(CACHE).then(cache=>cache.put(event.request,copy))}
    return response;
  }).catch(()=>caches.match('/'))));
});
