// Service worker do PWA. Suba VERSAO a cada publicação: a versão nova entra sozinha
// (skipWaiting + claim; o app recarrega quando não há formulário preenchido).
// Estratégia: rede primeiro; cache só como reserva offline dos arquivos do app.
// Nunca cacheia Supabase, CDN, nem nada que não seja GET do próprio site.
const VERSAO = "clas-v16-design";
const ARQUIVOS = [
  "./",
  "index.html",
  "config.js",
  "css/app.css?v=1",
  "js/app.js?v=1",
  "js/api.js",
  "js/ui.js",
  "js/navegacao.js",
  "js/tema.js",
  "js/ocr.js",
  "js/telas/_comum.js",
  "js/telas/aliancas.js",
  "js/telas/alts.js",
  "js/telas/aprovar-entregas.js",
  "js/telas/battle.js",
  "js/telas/blacklist.js",
  "js/telas/calendario.js",
  "js/telas/codigo.js",
  "js/telas/codigos.js",
  "js/telas/completar.js",
  "js/telas/cofre.js",
  "js/telas/config.js",
  "js/telas/defesa.js",
  "js/telas/entregas.js",
  "js/telas/ficha.js",
  "js/telas/fichas.js",
  "js/telas/fila.js",
  "js/telas/hoje.js",
  "js/telas/inicio.js",
  "js/telas/login.js",
  "js/telas/loot.js",
  "js/telas/metas.js",
  "js/telas/patentes.js",
  "js/telas/recrutamento.js",
  "js/telas/recrutar.js",
  "js/telas/registrar.js",
  "js/telas/status.js",
  "js/telas/sucessao.js",
  "js/telas/upkeep.js",
  "js/telas/wipe.js",
  "temas/lobo/logo.png",
  "temas/lobo/logo-escuro.png",
  "temas/lobo/logo-claro.png",
  "temas/lobo/icon-192.png",
  "temas/lobo/manifest.json",
  "temas/lobo/favicon-64.png"
];

self.addEventListener("install", (ev) => {
  ev.waitUntil(caches.open(VERSAO).then((c) => c.addAll(ARQUIVOS)).then(() => self.skipWaiting()));
});

self.addEventListener("activate", (ev) => {
  ev.waitUntil(
    caches.keys()
      .then((chaves) => Promise.all(chaves.filter((k) => k !== VERSAO).map((k) => caches.delete(k))))
      .then(() => self.clients.claim())
  );
});

self.addEventListener("fetch", (ev) => {
  const url = new URL(ev.request.url);
  if (ev.request.method !== "GET" || url.origin !== self.location.origin) return;
  if (url.pathname.endsWith("/js/demo.js")) return;
  ev.respondWith(
    fetch(ev.request)
      .then((resp) => {
        if (resp.ok) {
          const copia = resp.clone();
          caches.open(VERSAO).then((c) => c.put(ev.request, copia));
        }
        return resp;
      })
      .catch(() => caches.match(ev.request).then((r) => r || caches.match("index.html")))
  );
});
