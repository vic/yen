// Cross-origin isolation for a host that cannot set headers (GitHub Pages): this service worker adds
// COOP and COEP to every same-origin response, so `crossOriginIsolated` is true and the "Try it"
// guest can run its kernel in a worker on several CPUs (public/try/try.mjs).
// COEP `credentialless` keeps cross-origin images and scripts (badges, jsdelivr) loading: they are
// fetched without cookies. A browser without `credentialless` stays not isolated and the guest
// runs on one CPU on the page's thread.
self.addEventListener("install", () => self.skipWaiting());
self.addEventListener("activate", (event) => event.waitUntil(self.clients.claim()));

self.addEventListener("fetch", (event) => {
  const request = event.request;
  if (new URL(request.url).origin !== self.location.origin) return;
  // a request the cache alone may answer cannot be forwarded
  if (request.cache === "only-if-cached" && request.mode !== "same-origin") return;
  event.respondWith(
    fetch(request).then((response) => {
      // opaque and error responses pass unchanged: their headers cannot be rewritten
      if (response.status === 0) return response;
      const headers = new Headers(response.headers);
      headers.set("Cross-Origin-Opener-Policy", "same-origin");
      headers.set("Cross-Origin-Embedder-Policy", "credentialless");
      headers.set("Cross-Origin-Resource-Policy", "same-origin");
      return new Response(response.body, { status: response.status, statusText: response.statusText, headers });
    }),
  );
});
