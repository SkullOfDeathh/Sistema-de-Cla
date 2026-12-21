// Acesso a dados. Toda tela fala só com este módulo.
// Produção: Supabase (supabase-js@2 via jsdelivr). Desenvolvimento: ?demo=1 em localhost usa js/demo.js
// (dados falsos em memória — nunca liga em produção, ver ehDemo()).

const SUPABASE_JS = "https://cdn.jsdelivr.net/npm/@supabase/supabase-js@2.121.0/dist/umd/supabase.js";

let cliente = null;
let demo = null;

export function ehDemo(loc = window.location) {
  // demo (dados falsos, só em memória): localhost e prévias da Vercel; nunca no endereço de produção
  const local = loc.hostname === "localhost" || loc.hostname === "127.0.0.1" || /^cla-piloto-.+\.vercel\.app$/.test(loc.hostname);
  return local && new URLSearchParams(loc.search).get("demo") === "1";
}

function carregarScript(src) {
  return new Promise((ok, falha) => {
    const s = document.createElement("script");
    s.src = src;
    s.crossOrigin = "anonymous";
    s.onload = ok;
    s.onerror = () => falha(new Error("Não deu para carregar o sistema. Confere a internet e recarrega a página."));
    document.head.appendChild(s);
  });
}

export async function iniciar(site) {
  if (ehDemo()) {
    const m = await import("./demo.js");
    demo = m.criarDemo(site);
    return;
  }
  if (!window.supabase) await carregarScript(SUPABASE_JS);
  cliente = window.supabase.createClient(site.supabaseUrl, site.supabaseKey, {
    auth: { persistSession: true, autoRefreshToken: true, detectSessionInUrl: true, flowType: "pkce" },
  });
}

function falhaSe(error) {
  if (error) {
    const e = new Error(error.message || "Erro no servidor");
    e.codigo = error.code;
    e.detalhe = error.details;
    throw e;
  }
}

// ---------- auth ----------
export async function sessao() {
  if (demo) return demo.sessao();
  const { data, error } = await cliente.auth.getSession();
  falhaSe(error);
  return data.session;
}
export function aoMudarSessao(cb) {
  if (demo) return demo.aoMudarSessao(cb);
  cliente.auth.onAuthStateChange((evento, s) => cb(evento, s));
}
export async function entrarGoogle() {
  if (demo) return demo.entrarGoogle();
  const redirectTo = window.location.origin + window.location.pathname + window.location.search;
  const { error } = await cliente.auth.signInWithOAuth({ provider: "google", options: { redirectTo } });
  falhaSe(error);
}
export async function entrarEmail(email, senha) {
  if (demo) return demo.entrarEmail(email, senha);
  const { error } = await cliente.auth.signInWithPassword({ email, password: senha });
  falhaSe(error);
}
export async function criarConta(email, senha, nome) {
  if (demo) return demo.criarConta(email, senha, nome);
  const emailRedirectTo = window.location.origin + window.location.pathname + window.location.search;
  const { data, error } = await cliente.auth.signUp({ email, password: senha, options: { data: { nome }, emailRedirectTo } });
  falhaSe(error);
  return { precisaConfirmar: !data.session };
}
export async function esqueciSenha(email) {
  if (demo) return demo.esqueciSenha(email);
  const redirectTo = window.location.origin + window.location.pathname + window.location.search;
  const { error } = await cliente.auth.resetPasswordForEmail(email, { redirectTo });
  falhaSe(error);
}
export async function sair() {
  if (demo) return demo.sair();
  await cliente.auth.signOut();
}

// ---------- dados genéricos ----------
/** rpc('nome', {p_x: 1}) → data */
export async function rpc(nome, args = {}) {
  if (demo) return demo.rpc(nome, args);
  const { data, error } = await cliente.rpc(nome, args);
  falhaSe(error);
  return data;
}

/**
 * ler('tabela', { select:'*', filtros:[['col','eq',v]], ordem:[['col', true]], limite:50, um:false })
 * ops: eq, neq, in, is, gte, lte, gt, lt
 */
export async function ler(tabela, opcoes = {}) {
  if (demo) return demo.ler(tabela, opcoes);
  let q = cliente.from(tabela).select(opcoes.select || "*");
  for (const [col, op, val] of opcoes.filtros || []) q = q[op](col, val);
  for (const [col, asc] of opcoes.ordem || []) q = q.order(col, { ascending: asc !== false });
  if (opcoes.limite) q = q.limit(opcoes.limite);
  const { data, error } = opcoes.um ? await q.maybeSingle() : await q;
  falhaSe(error);
  return data;
}

export async function atualizar(tabela, valores, filtros) {
  if (demo) return demo.atualizar(tabela, valores, filtros);
  let q = cliente.from(tabela).update(valores);
  for (const [col, op, val] of filtros) q = q[op](col, val);
  const { error } = await q;
  falhaSe(error);
}

// ---------- storage (bucket 'prints') ----------
export async function enviarPrint(caminho, blob) {
  if (demo) return demo.enviarPrint(caminho, blob);
  const { error } = await cliente.storage.from("prints").upload(caminho, blob, { contentType: "image/jpeg", upsert: false });
  falhaSe(error);
  return caminho;
}
export async function urlPrint(caminho, segundos = 600) {
  if (!caminho) return null;
  if (demo) return demo.urlPrint(caminho);
  const { data, error } = await cliente.storage.from("prints").createSignedUrl(caminho, segundos);
  falhaSe(error);
  return data.signedUrl;
}

// ---------- edge functions ----------
export async function funcao(nome, body) {
  if (demo) return demo.funcao(nome, body);
  const { data, error } = await cliente.functions.invoke(nome, { body });
  if (error) {
    let msg = error.message;
    try {
      const corpo = await error.context?.json?.();
      if (corpo?.erro || corpo?.error) msg = corpo.erro || corpo.error;
    } catch { /* corpo não é JSON */ }
    throw new Error(msg || `Falha em ${nome}`);
  }
  return data;
}

/** PUT direto numa URL assinada (provas da blacklist). */
export async function enviarParaUrl(url, arquivo) {
  if (demo) return demo.enviarParaUrl(url, arquivo);
  const r = await fetch(url, { method: "PUT", headers: { "Content-Type": arquivo.type || "application/octet-stream" }, body: arquivo });
  if (!r.ok) throw new Error("Não deu para enviar a prova. Tenta de novo.");
}

// ---------- realtime (opcional, só para badges) ----------
export function ouvir(tabela, filtro, cb) {
  if (demo || !cliente) return () => {};
  const canal = cliente.channel(`rt-${tabela}-${Math.random().toString(36).slice(2, 8)}`)
    .on("postgres_changes", { event: "*", schema: "public", table: tabela, filter: filtro }, cb)
    .subscribe();
  return () => cliente.removeChannel(canal);
}
