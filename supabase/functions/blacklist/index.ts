// blacklist (projeto do clã) — proxy do clã para a central. Regra 1: seguidor nunca passa
// (tem_permissao exige ficha ativa + patente com a permissão). Regra 7: registrar exige provas.
// Rotas (POST /functions/v1/blacklist/<rota>):
//   consultar   {id_oxide}                                  → blacklist_consultar
//   registrar   {id_oxide, nick, tipo, descricao, provas[]} → blacklist_registrar
//   responder   {ocorrencia_id, texto, contato?, provas?}   → blacklist_consultar
//   upload-url  {extensao}                                  → blacklist_registrar ou blacklist_consultar
//   provas      {ocorrencia_id}                             → blacklist_consultar
// Secrets: CENTRAL_URL, CENTRAL_CLA_ID, CENTRAL_CLA_SECRET (+ opcional ALLOWED_ORIGINS). Nunca logados.
import { createClient } from "npm:@supabase/supabase-js@2.49.1";

const SUPABASE_URL = Deno.env.get("SUPABASE_URL")!;
import { ANON, SERVICE, cabecalhosCentral } from "./segredos.ts";

const ROTAS: Record<string, { perms: string[]; acao: string }> = {
  "consultar": { perms: ["blacklist_consultar"], acao: "blacklist_consultar" },
  "registrar": { perms: ["blacklist_registrar"], acao: "blacklist_registrar" },
  "responder": { perms: ["blacklist_consultar"], acao: "blacklist_responder" },
  "upload-url": { perms: ["blacklist_registrar", "blacklist_consultar"], acao: "blacklist_upload" },
  "provas": { perms: ["blacklist_consultar"], acao: "blacklist_provas" },
};

// Ligação com a central: secret de ambiente OU tabela privada do clã (privado.config, só service role).
let CFG: Record<string, string> | null = null;
async function cfg(k: string): Promise<string> {
  const e = Deno.env.get(k);
  if (e) return e;
  if (!CFG) {
    const a = createClient(SUPABASE_URL, SERVICE, { auth: { persistSession: false } });
    const { data } = await a.rpc("config_central");
    CFG = (data ?? {}) as Record<string, string>;
  }
  return CFG[k] ?? "";
}

function cors(req: Request): Record<string, string> {
  const lista = (Deno.env.get("ALLOWED_ORIGINS") ?? "").split(",").map((s) => s.trim()).filter(Boolean);
  const origin = req.headers.get("origin") ?? "";
  const allow = lista.length === 0 ? "*" : lista.includes(origin) ? origin : lista[0];
  return {
    "Access-Control-Allow-Origin": allow,
    "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
    "Access-Control-Allow-Methods": "POST, OPTIONS",
    "Vary": "Origin",
  };
}
const resp = (req: Request, status: number, body: unknown) =>
  new Response(JSON.stringify(body), {
    status, headers: { ...cors(req), "Content-Type": "application/json", "Cache-Control": "no-store" },
  });

async function central(rota: string, body: unknown): Promise<{ status: number; data: any }> {
  const base = (await cfg("CENTRAL_URL")).replace(/\/+$/, "");
  const ctl = new AbortController();
  const t = setTimeout(() => ctl.abort(), 12000);
  try {
    const r = await fetch(`${base}${rota}`, {
      method: "POST",
      headers: { "Content-Type": "application/json", ...(await cabecalhosCentral(cfg)) },
      body: JSON.stringify(body),
      signal: ctl.signal,
    });
    let data: any = null;
    try { data = await r.json(); } catch { data = null; }
    return { status: r.status, data };
  } catch {
    return { status: 0, data: null };
  } finally {
    clearTimeout(t);
  }
}

// Só repassa campos conhecidos (o front não escolhe autor_ref nem outros campos da central)
function montarCorpo(rota: string, b: any, userId: string): Record<string, unknown> {
  switch (rota) {
    case "consultar": return { id_oxide: String(b?.id_oxide ?? "").trim() };
    case "registrar": return {
      id_oxide: String(b?.id_oxide ?? "").trim(), nick: b?.nick, tipo: b?.tipo,
      descricao: b?.descricao, provas: b?.provas, autor_ref: userId,
    };
    case "responder": return {
      ocorrencia_id: b?.ocorrencia_id, texto: b?.texto, contato: b?.contato ?? null, provas: b?.provas ?? [],
    };
    case "upload-url": return { extensao: b?.extensao };
    case "provas": return { ocorrencia_id: b?.ocorrencia_id };
    default: return {};
  }
}

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: cors(req) });
  if (req.method !== "POST") return resp(req, 405, { erro: "metodo_nao_permitido" });

  const rota = new URL(req.url).pathname.replace(/^.*\/blacklist\/?/, "");
  const cfg = ROTAS[rota];
  if (!cfg) return resp(req, 404, { erro: "rota_inexistente" });

  const auth = req.headers.get("Authorization") ?? "";
  if (!auth.startsWith("Bearer ")) return resp(req, 401, { erro: "login_necessario" });
  const usuario = createClient(SUPABASE_URL, ANON, {
    global: { headers: { Authorization: auth } },
    auth: { persistSession: false },
  });
  const { data: u, error: eu } = await usuario.auth.getUser(auth.slice(7));
  if (eu || !u?.user) return resp(req, 401, { erro: "login_necessario" });

  // Permissão no banco, com o JWT do usuário. Módulo blacklist não é desligável (sistema central).
  let pode = false;
  for (const p of cfg.perms) {
    const { data, error } = await usuario.rpc("tem_permissao", { p_chave: p });
    if (!error && data === true) { pode = true; break; }
  }
  if (!pode) return resp(req, 403, { erro: "sem_permissao" });

  if (!(await cfg("CENTRAL_URL")) || !(await cfg("CENTRAL_CLA_ID")) || !(await cfg("CENTRAL_CLA_SECRET"))) {
    return resp(req, 503, { erro: "central_nao_configurada" });
  }

  let body: any;
  try { body = await req.json(); } catch { return resp(req, 400, { erro: "json_invalido" }); }

  const r = await central(`/blacklist/${rota}`, montarCorpo(rota, body, u.user.id));
  if (r.status === 0) return resp(req, 502, { erro: "central_indisponivel" });
  if (r.status === 401) return resp(req, 502, { erro: "central_recusou_credencial" });

  // auditoria no clã (quem fez o quê), sem guardar o conteúdo da ocorrência
  const admin = createClient(SUPABASE_URL, SERVICE, { auth: { persistSession: false } });
  await admin.rpc("registrar_evento_central", {
    p_user: u.user.id, p_acao: cfg.acao,
    p_registro: String(body?.id_oxide ?? body?.ocorrencia_id ?? r.data?.ocorrencia_id ?? ""),
    p_dados: { status: r.status, resultado: r.data?.erro ?? "ok" },
  });

  return resp(req, r.status, r.data ?? { erro: "resposta_invalida_da_central" });
});
