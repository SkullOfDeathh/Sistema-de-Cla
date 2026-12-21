// promocao-validar (projeto do clã) — regra 2: valida ID no Oxide → consulta blacklist → oficial decide.
// Chamado pelo front de quem tem `aprovacoes_membros` (seguidor nunca chega aqui: tem_permissao exige ficha).
// Fluxo: JWT do usuário → checa permissão e pedido (RLS do clã) → central /validar-id + /blacklist/consultar
//        → grava com service role via rpc gravar_validacao_promocao.
// Secrets: CENTRAL_URL, CENTRAL_CLA_ID, CENTRAL_CLA_SECRET (+ opcional ALLOWED_ORIGINS). Nunca logados.
import { createClient } from "npm:@supabase/supabase-js@2.49.1";

const SUPABASE_URL = Deno.env.get("SUPABASE_URL")!;
import { ANON, SERVICE, cabecalhosCentral } from "./segredos.ts";
const UUID_RE = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;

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

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: cors(req) });
  if (req.method !== "POST") return resp(req, 405, { erro: "metodo_nao_permitido" });

  const auth = req.headers.get("Authorization") ?? "";
  if (!auth.startsWith("Bearer ")) return resp(req, 401, { erro: "login_necessario" });
  const usuario = createClient(SUPABASE_URL, ANON, {
    global: { headers: { Authorization: auth } },
    auth: { persistSession: false },
  });
  const { data: u, error: eu } = await usuario.auth.getUser(auth.slice(7));
  if (eu || !u?.user) return resp(req, 401, { erro: "login_necessario" });

  let body: any;
  try { body = await req.json(); } catch { return resp(req, 400, { erro: "json_invalido" }); }
  const pedidoId = String(body?.pedido_id ?? "");
  if (!UUID_RE.test(pedidoId)) return resp(req, 400, { erro: "pedido_invalido" });

  // Permissão checada no banco com o JWT do usuário (regras 1 e 8)
  const { data: pode, error: ep } = await usuario.rpc("tem_permissao", { p_chave: "aprovacoes_membros" });
  if (ep || pode !== true) return resp(req, 403, { erro: "sem_permissao" });

  // RLS garante que o pedido é do clã do usuário
  const { data: pedido, error: ep2 } = await usuario
    .from("pedidos_promocao").select("id, cla_id, id_oxide, status, validacao")
    .eq("id", pedidoId).maybeSingle();
  if (ep2 || !pedido) return resp(req, 404, { erro: "pedido_nao_encontrado" });
  const { data: meuCla } = await usuario.rpc("meu_cla");
  if (!meuCla || meuCla !== pedido.cla_id) return resp(req, 404, { erro: "pedido_nao_encontrado" });
  if (pedido.status !== "aberto") return resp(req, 409, { erro: "pedido_nao_esta_aberto" });

  if (!(await cfg("CENTRAL_URL")) || !(await cfg("CENTRAL_CLA_ID")) || !(await cfg("CENTRAL_CLA_SECRET"))) {
    return resp(req, 503, { erro: "central_nao_configurada" });
  }

  // 1) Validação do ID (válido é definitivo; não gasta cota de novo)
  let validacao: string = pedido.validacao === "valido" ? "valido" : "erro";
  if (pedido.validacao !== "valido") {
    const v = await central("/validar-id", { id_oxide: pedido.id_oxide });
    const val = v.data?.validacao;
    validacao = v.status === 200 && ["valido", "invalido", "sem_cota", "erro"].includes(val) ? val : "erro";
  }

  // 2) Blacklist (só contagens ficam no pedido; detalhes só pela função `blacklist`)
  const b = await central("/blacklist/consultar", { id_oxide: pedido.id_oxide });
  let blacklist: Record<string, unknown> | null = null;
  if (b.status === 200 && b.data && typeof b.data.total === "number") {
    blacklist = {
      total: b.data.total, confirmadas: b.data.confirmadas, relatadas: b.data.relatadas,
      clas_distintos: b.data.clas_distintos, expiradas: b.data.expiradas, consultado_em: b.data.consultado_em,
    };
  } else if (validacao === "valido") {
    // Regra 2: sem blacklist consultada não pode aprovar → pedido fica em 'erro' até nova tentativa
    validacao = "erro";
  }

  const admin = createClient(SUPABASE_URL, SERVICE, { auth: { persistSession: false } });
  const { error: eg } = await admin.rpc("gravar_validacao_promocao", {
    p_pedido: pedido.id, p_validacao: validacao, p_blacklist: blacklist,
  });
  if (eg) return resp(req, 500, { erro: "erro_ao_gravar" });
  await admin.rpc("registrar_evento_central", {
    p_user: u.user.id, p_acao: "validar_promocao", p_registro: pedido.id,
    p_dados: { validacao, blacklist_total: blacklist?.total ?? null },
  });

  return resp(req, 200, { pedido_id: pedido.id, validacao, blacklist, pode_aprovar: validacao === "valido" });
});
