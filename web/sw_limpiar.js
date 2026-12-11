// Reemplaza al service worker de Flutter que tenían las versiones anteriores:
// borra lo guardado, se da de baja y recarga las pestañas abiertas con la
// versión nueva. Se copia como flutter_service_worker.js al publicar.
self.addEventListener('install', function () {
  self.skipWaiting();
});
self.addEventListener('activate', function (e) {
  e.waitUntil(
    (async function () {
      for (const k of await caches.keys()) await caches.delete(k);
      await self.registration.unregister();
      for (const c of await self.clients.matchAll({ type: 'window' })) c.navigate(c.url);
    })()
  );
});
