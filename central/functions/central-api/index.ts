// central-api — validação de ID no Oxide + blacklist (projeto central).
// Server-to-server: chamada só pelas edge functions dos clãs. Sem CORS para navegador.
// Autenticação: x-cla-id + x-cla-secret (sha256, comparação em tempo constante).
// Rotas /moderar/*: x-moderador-secret (secret MODERADOR_SECRET) + x-moderador (nome cadastrado).
// Banco: schema `central` (não exposto à API REST) via conexão direta SUPABASE_DB_URL.
// NUNCA logar VOLSEVER_API_KEY, x-cla-secret ou x-moderador-secret.
import postgres from "npm:postgres@3.4.5";
import { createClient } from "npm:@supabase/supabase-js@2.49.1";

const DB_URL = Deno.env.get("SUPABASE_DB_URL")!;
const sql = postgres(DB_URL, { prepare: false, max: 3, idle_timeout: 20 });

const VOLSEVER_URL = "https://gate.volsever.com/proxy/api/game/oxide-survival-island";
const BUCKET = "central-provas";
const ID_RE = /^[0-9A-Z]{1,8}(-[0-9A-Z]{1,8}){0,5}$/;
const UUID_RE = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;
const TIPOS = ["roubo_cofre", "traicao", "golpe", "outro"];
const EXT_OK = ["png", "jpg", "jpeg", "webp", "mp4", "webm", "mov"];

const enc = new TextEncoder();

function json(status: number, body: unknown) {
  // Sem Access-Control-Allow-Origin: navegador não consegue ler a resposta.
  return new Response(JSON.stringify(body), {
    status,
    headers: { "Content-Type": "application/json", "Cache-Control": "no-store" },
  });
}
const erro = (status: number, codigo: string, extra: Record<string, unknown> = {}) =>
  json(status, { erro: codigo, ...extra });

async function sha256(texto: string): Promise<Uint8Array> {
  return new Uint8Array(await crypto.subtle.digest("SHA-256", enc.encode(texto)));
}
function hexToBytes(hex: string): Uint8Array {
  const out = new Uint8Array(hex.length / 2);
  for (let i = 0; i < out.length; i++) out[i] = parseInt(hex.substr(i * 2, 2), 16);
  return out;
}
function iguais(a: Uint8Array, b: Uint8Array): boolean {
  if (a.length !== b.length) return false;
  let d = 0;
  for (let i = 0; i < a.length; i++) d |= a[i] ^ b[i];
  return d === 0;
}
const HASH_FALSO = "0".repeat(64);

type Cla = { id: string; nome: string; slug: string };

async function autenticarCla(req: Request): Promise<Cla | null> {
  const id = req.headers.get("x-cla-id") ?? "";
  const segredo = req.headers.get("x-cla-secret") ?? "";
  const calc = await sha256(segredo);
  let row: { id: string; nome: string; slug: string; segredo_hash: string } | undefined;
  if (UUID_RE.test(id)) {
    [row] = await sql`select id, nome, slug, segredo_hash from central.clas_sistema where id = ${id} and ativo`;
  }
  // compara sempre (hash falso quando não existe) para não vazar existência pelo tempo
  const ok = iguais(calc, hexToBytes(row?.segredo_hash ?? HASH_FALSO));
  return ok && row && segredo.length >= 32 ? { id: row.id, nome: row.nome, slug: row.slug } : null;
}

async function autenticarModerador(req: Request): Promise<{ id: string; nome: string } | null | "sem_config"> {
  const esperado = Deno.env.get("MODERADOR_SECRET") ?? "";
  if (esperado.length < 32) return "sem_config";
  const recebido = req.headers.get("x-moderador-secret") ?? "";
  if (!iguais(await sha256(recebido), await sha256(esperado))) return null;
  const nome = (req.headers.get("x-moderador") ?? "").trim();
  if (!nome) return { id: "", nome: "" }; // só serve para cadastrar moderador
  const [m] = await sql`select id, nome from central.moderadores where nome = ${nome} and ativo`;
  return m ? { id: m.id, nome: m.nome } : { id: "", nome };
}

async function registrarChamada(cla: string | null, rota: string, idOxide: string | null, resultado: string) {
  try {
    await sql`insert into central.chamadas(cla_id, rota, id_oxide, resultado)
              values (${cla}, ${rota}, ${idOxide}, ${resultado})`;
  } catch (_) { /* auditoria não derruba a resposta */ }
}

// ---------- Volsever (parser defensivo — ver docs/DECISOES.md) ----------
type Resultado = "valido" | "invalido" | "erro";
async function consultarVolsever(id: string, chave: string): Promise<Resultado> {
  const ctl = new AbortController();
  const t = setTimeout(() => ctl.abort(), 8000);
  try {
    const r = await fetch(`${VOLSEVER_URL}?id=${encodeURIComponent(id)}`, {
      headers: { "X-API-Key": chave, Accept: "application/json" },
      signal: ctl.signal,
    });
    const txt = await r.text();
    if (r.status === 404) return "invalido";
    if (r.status === 401 || r.status === 403 || r.status === 429 || r.status >= 500) return "erro";
    if (!r.ok) return r.status === 400 || r.status === 422 ? "invalido" : "erro";
    let body: unknown = null;
    try { body = JSON.parse(txt); } catch { body = null; }
    const b = interpretar(body);
    if (b !== null) return b ? "valido" : "invalido";
    return "erro"; // 200 sem campo reconhecível: não arrisca dizer válido
  } catch {
    return "erro";
  } finally {
    clearTimeout(t);
  }
}
function interpretar(body: unknown): boolean | null {
  if (typeof body === "boolean") return body;
  if (!body || typeof body !== "object") return null;
  const o = body as Record<string, unknown>;
  for (const k of ["valid", "isValid", "is_valid", "exists", "found", "valido"]) {
    if (typeof o[k] === "boolean") return o[k] as boolean;
  }
  for (const k of ["status", "result", "resultado"]) {
    const v = o[k];
    if (typeof v === "string") {
      const s = v.toLowerCase();
      if (["valid", "valido", "válido", "exists", "found", "ok"].includes(s)) return true;
      if (["invalid", "invalido", "inválido", "not_found", "notfound", "not found"].includes(s)) return false;
    }
    if (typeof v === "boolean") return v;
  }
  if (o.data && typeof o.data === "object") return interpretar(o.data);
  // "success" sozinho é ambíguo (pode ser só "a chamada funcionou"): só vale se não houver outro campo
  if (typeof o.success === "boolean" && Object.keys(o).length <= 2) return o.success as boolean;
  return null;
}

// ---------- Rotas de clã ----------
async function validarId(cla: Cla, body: Record<string, unknown>, chaveDoCla: string) {
  const id = String(body.id_oxide ?? "").replace(/\s+/g, "").toUpperCase();
  if (!ID_RE.test(id)) return erro(400, "id_oxide_invalido");
  const [{ estado }] = await sql`select central.cache_id(${id}) as estado`;
  if (estado === "valido" || estado === "invalido") {
    await registrarChamada(cla.id, "validar-id", id, `cache:${estado}`);
    return json(200, { validacao: estado, cache: true });
  }
  // Cada clã usa a PRÓPRIA chave da Volsever (cota própria). A da central só é usada se o clã não mandar a sua.
  const propria = chaveDoCla.length >= 8;
  const chave = propria ? chaveDoCla : (Deno.env.get("VOLSEVER_API_KEY") ?? "");
  if (!chave) {
    await registrarChamada(cla.id, "validar-id", id, "sem_chave");
    return json(200, { validacao: "sem_cota", motivo: "chave_nao_configurada" });
  }
  const [{ pode }] = propria ? [{ pode: true }] : await sql`select central.cla_pode_validar(${cla.id}) as pode`;
  if (!pode) {
    await registrarChamada(cla.id, "validar-id", id, "sem_cota_cla");
    return json(200, { validacao: "sem_cota", motivo: "limite_do_cla_hoje" });
  }
  const [{ ok }] = propria ? [{ ok: true }] : await sql`select central.reservar_cota() as ok`;
  if (!ok) {
    await registrarChamada(cla.id, "validar-id", id, "sem_cota");
    return json(200, { validacao: "sem_cota", motivo: "cota_diaria_esgotada" });
  }
  const res = await consultarVolsever(id, chave);
  if (res !== "erro") await sql`select central.gravar_cache(${id}, ${res === "valido"})`;
  await registrarChamada(cla.id, "validar-id", id, res);
  return json(200, { validacao: res, cache: false });
}

async function consultar(cla: Cla, body: Record<string, unknown>) {
  const id = String(body.id_oxide ?? "").replace(/\s+/g, "").toUpperCase();
  if (!ID_RE.test(id)) return erro(400, "id_oxide_invalido");
  const [{ r }] = await sql`select central.consultar_blacklist(${id}) as r`;
  await registrarChamada(cla.id, "blacklist/consultar", id, `total:${r.total}`);
  return json(200, r);
}

function provaValida(p: unknown, claId: string): p is string {
  if (typeof p !== "string" || p.length > 500) return false;
  if (p.startsWith("https://")) { try { new URL(p); return true; } catch { return false; } }
  // caminho no bucket central-provas, sempre dentro da pasta do próprio clã
  return new RegExp(`^${claId}/[0-9a-zA-Z._-]{1,120}$`).test(p) && !p.includes("..");
}

function msgBanco(e: unknown): string {
  const m = (e as { message?: string })?.message ?? "";
  return ["cla_inativo", "cla_punido", "limite_semanal", "sem_provas", "ja_registrada",
    "ocorrencia_nao_encontrada", "ocorrencia_encerrada", "ocorrencia_nao_ativa", "acao_invalida",
    "resposta_nao_encontrada", "resposta_ja_decidida", "moderador_invalido"].find((k) => m.includes(k)) ?? "erro_interno";
}

async function registrar(cla: Cla, body: Record<string, unknown>) {
  const id = String(body.id_oxide ?? "").replace(/\s+/g, "").toUpperCase();
  const nick = String(body.nick ?? "").trim();
  const tipo = String(body.tipo ?? "");
  const descricao = String(body.descricao ?? "").trim();
  const provas = Array.isArray(body.provas) ? body.provas : [];
  const autor = body.autor_ref == null ? null : String(body.autor_ref).slice(0, 80);
  if (!ID_RE.test(id)) return erro(400, "id_oxide_invalido");
  if (!nick || nick.length > 40) return erro(400, "nick_invalido");
  if (!TIPOS.includes(tipo)) return erro(400, "tipo_invalido");
  if (descricao.length < 10 || descricao.length > 2000) return erro(400, "descricao_invalida");
  if (provas.length < 1 || provas.length > 10) return erro(400, "provas_obrigatorias");
  if (!provas.every((p) => provaValida(p, cla.id))) return erro(400, "prova_invalida");
  try {
    const [{ id: oc }] = await sql`select central.registrar_ocorrencia(${cla.id}, ${autor}, ${id}, ${nick},
      ${tipo}, ${descricao}, ${provas as string[]}::text[]) as id`;
    await registrarChamada(cla.id, "blacklist/registrar", id, "ok");
    return json(201, { ocorrencia_id: oc, nivel: "relatado" });
  } catch (e) {
    const c = msgBanco(e);
    await registrarChamada(cla.id, "blacklist/registrar", id, c);
    const st = c === "limite_semanal" ? 429 : c === "cla_punido" || c === "cla_inativo" ? 403
      : c === "ja_registrada" ? 409 : c === "erro_interno" ? 500 : 400;
    return erro(st, c);
  }
}

async function responder(cla: Cla, body: Record<string, unknown>) {
  const oc = String(body.ocorrencia_id ?? "");
  const texto = String(body.texto ?? "").trim();
  const contato = body.contato == null ? null : String(body.contato).trim().slice(0, 200);
  const provas = Array.isArray(body.provas) ? body.provas : [];
  if (!UUID_RE.test(oc)) return erro(400, "ocorrencia_invalida");
  if (texto.length < 10 || texto.length > 2000) return erro(400, "texto_invalido");
  if (provas.length > 10 || !provas.every((p) => provaValida(p, cla.id))) return erro(400, "prova_invalida");
  const [o] = await sql`select id, status from central.ocorrencias where id = ${oc}`;
  if (!o) return erro(404, "ocorrencia_nao_encontrada");
  const [{ n }] = await sql`select count(*)::int as n from central.respostas
                            where ocorrencia_id = ${oc} and status = 'pendente'`;
  if (n >= 3) return erro(429, "respostas_pendentes_demais");
  const [r] = await sql`insert into central.respostas(ocorrencia_id, cla_envio, texto, contato, provas)
    values (${oc}, ${cla.id}, ${texto}, ${contato}, ${provas as string[]}::text[]) returning id`;
  await registrarChamada(cla.id, "blacklist/responder", null, "ok");
  return json(201, { resposta_id: r.id, status: "pendente" });
}

function storage() {
  const url = Deno.env.get("SUPABASE_URL")!;
  const key = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!;
  return createClient(url, key, { auth: { persistSession: false } }).storage.from(BUCKET);
}

async function uploadUrl(cla: Cla, body: Record<string, unknown>) {
  const ext = String(body.extensao ?? "").toLowerCase().replace(/^\./, "");
  if (!EXT_OK.includes(ext)) return erro(400, "extensao_invalida");
  const path = `${cla.id}/${crypto.randomUUID()}.${ext}`;
  const { data, error } = await storage().createSignedUploadUrl(path);
  if (error || !data) return erro(500, "erro_storage");
  return json(200, { path, signed_url: data.signedUrl, token: data.token });
}

async function provaUrl(cla: Cla, body: Record<string, unknown>) {
  // Só líderes do sistema (qualquer clã autenticado) veem provas de ocorrências ATIVAS.
  const oc = String(body.ocorrencia_id ?? "");
  if (!UUID_RE.test(oc)) return erro(400, "ocorrencia_invalida");
  const [o] = await sql`select provas from central.ocorrencias o
                        where id = ${oc} and central.status_efetivo(o) = 'ativa'`;
  if (!o) return erro(404, "ocorrencia_nao_encontrada");
  const urls: string[] = [];
  for (const p of o.provas as string[]) {
    if (p.startsWith("https://")) { urls.push(p); continue; }
    const { data } = await storage().createSignedUrl(p, 300);
    if (data?.signedUrl) urls.push(data.signedUrl);
  }
  await registrarChamada(cla.id, "blacklist/provas", null, String(urls.length));
  return json(200, { urls, expira_em_s: 300 });
}

// ---------- Rotas de moderação ----------
async function moderar(rota: string, mod: { id: string; nome: string }, body: Record<string, unknown>) {
  if (rota === "/moderar/moderador") {
    const nome = String(body.nome ?? "").trim();
    if (nome.length < 2 || nome.length > 40) return erro(400, "nome_invalido");
    const [m] = await sql`insert into central.moderadores(nome, descricao) values (${nome}, ${String(body.descricao ?? "") || null})
      on conflict (nome) do update set ativo = true returning id, nome`;
    return json(200, { moderador: m });
  }
  if (!mod.id) return erro(403, "moderador_nao_cadastrado");
  const motivo = String(body.motivo ?? "").trim();
  if (rota === "/moderar/fila") {
    const ocorrencias = await sql`
      select o.id, o.id_oxide, o.nick_na_epoca, o.tipo, o.descricao, o.provas, o.nivel, o.status,
             o.expira_em, o.criado_em, c.nome as cla_autor, o.autor_ref
        from central.ocorrencias o join central.clas_sistema c on c.id = o.cla_autor
       where o.status = 'ativa' and o.nivel = 'relatado' order by o.criado_em limit 100`;
    const respostas = await sql`
      select r.id, r.ocorrencia_id, r.texto, r.contato, r.provas, r.criado_em, c.nome as cla_envio
        from central.respostas r join central.clas_sistema c on c.id = r.cla_envio
       where r.status = 'pendente' order by r.criado_em limit 100`;
    const [cota] = await sql`select coalesce((select usadas from central.cota_diaria
                             where dia = (now() at time zone 'utc')::date), 0) as usadas_hoje,
                             central.cfg_int('volsever_limite_dia', 45) as limite`;
    return json(200, { ocorrencias, respostas, cota });
  }
  if (motivo.length < 5) return erro(400, "motivo_obrigatorio");
  try {
    if (rota === "/moderar/ocorrencia") {
      const oc = String(body.ocorrencia_id ?? "");
      const acao = String(body.acao ?? "");
      if (!UUID_RE.test(oc)) return erro(400, "ocorrencia_invalida");
      if (!["confirmar", "revogar", "marcar_falsa", "expirar"].includes(acao)) return erro(400, "acao_invalida");
      const dias = body.punir_dias == null ? null : Math.max(0, Math.min(365, Number(body.punir_dias) | 0));
      const [{ r }] = await sql`select central.moderar_ocorrencia(${mod.id}, ${oc}, ${acao}, ${motivo}, ${dias}) as r`;
      return json(200, { ocorrencia: r });
    }
    if (rota === "/moderar/resposta") {
      const rid = String(body.resposta_id ?? "");
      if (!UUID_RE.test(rid) || typeof body.aceitar !== "boolean") return erro(400, "parametros_invalidos");
      await sql`select central.moderar_resposta(${mod.id}, ${rid}, ${body.aceitar}, ${motivo})`;
      return json(200, { ok: true });
    }
  } catch (e) {
    const c = msgBanco(e);
    return erro(c === "erro_interno" ? 500 : 400, c);
  }
  return erro(404, "rota_inexistente");
}

// ---------- Roteador ----------
Deno.serve(async (req) => {
  if (req.method !== "POST") return erro(405, "metodo_nao_permitido");
  const url = new URL(req.url);
  const rota = url.pathname.replace(/^.*\/central-api/, "") || "/";
  let body: Record<string, unknown> = {};
  try {
    const t = await req.text();
    if (t.length > 20000) return erro(413, "corpo_grande_demais");
    body = t ? JSON.parse(t) : {};
    if (typeof body !== "object" || body === null || Array.isArray(body)) return erro(400, "json_invalido");
  } catch {
    return erro(400, "json_invalido");
  }
  try {
    if (rota.startsWith("/moderar/")) {
      const mod = await autenticarModerador(req);
      if (mod === "sem_config") return erro(503, "moderacao_nao_configurada");
      if (!mod) return erro(401, "nao_autorizado");
      return await moderar(rota, mod, body);
    }
    const cla = await autenticarCla(req);
    if (!cla) return erro(401, "nao_autorizado");
    switch (rota) {
      case "/validar-id": return await validarId(cla, body, req.headers.get("x-volsever-key") ?? "");
      case "/blacklist/consultar": return await consultar(cla, body);
      case "/blacklist/registrar": return await registrar(cla, body);
      case "/blacklist/responder": return await responder(cla, body);
      case "/blacklist/upload-url": return await uploadUrl(cla, body);
      case "/blacklist/provas": return await provaUrl(cla, body);
      default: return erro(404, "rota_inexistente");
    }
  } catch (e) {
    // loga só o tipo do erro, nunca headers/corpo
    console.error("central-api erro", rota, (e as Error)?.name ?? "erro");
    if (rota === "/validar-id") return json(200, { validacao: "erro" });
    return erro(500, "erro_interno");
  }
});
