// MODO DEMONSTRAÇÃO — só em localhost com ?demo=1 (ver api.ehDemo). Dados falsos em memória,
// nada vai para servidor. Serve para ver e testar as telas sem banco.
// Personas: ?como=anon|seguidor|membro|lider  (ou entra com e-mail lider@… / membro@… / qualquer@…)

const uid = () => (crypto.randomUUID ? crypto.randomUUID() : String(Math.random()).slice(2));
const agora = () => new Date().toISOString();
const diasAtras = (d, h = 0) => new Date(Date.now() - d * 864e5 - h * 36e5).toISOString();
const hoje = () => new Date().toISOString().slice(0, 10);

const PERMS_TODAS = ["membros_ver", "membros_gerenciar", "membros_patentes", "dados_sensiveis_ver", "aprovacoes_membros", "codigos_gerar", "patentes_gerenciar", "farm_metas", "farm_aprovar_entregas", "relatorios_ver", "cofre_ver", "cofre_registrar", "cofre_aprovar", "cofre_conferir", "loot_registrar", "loot_aprovar", "calendario_gerenciar", "wipe_gerenciar", "defesa_gerenciar", "battle_gerenciar", "aliancas_gerenciar", "upkeep_gerenciar", "sucessao_gerenciar", "recrutamento_gerenciar", "blacklist_consultar", "blacklist_registrar", "config_cla"];
const DESCR = { membros_ver: "Ver lista e fichas do clã", membros_gerenciar: "Editar fichas, status e grupo", membros_patentes: "Mudar a patente de um membro", dados_sensiveis_ver: "Ver idade e ID no Oxide de outros membros", aprovacoes_membros: "Aprovar promoção seguidor → membro", codigos_gerar: "Gerar códigos de entrada", patentes_gerenciar: "Criar/editar patentes e permissões", farm_metas: "Definir metas e recursos", farm_aprovar_entregas: "Aprovar ou recusar entregas", relatorios_ver: "Ver números, todas as entregas e fila do líder", cofre_ver: "Ver saldo e log do cofre", cofre_registrar: "Lançar depósito/retirada/pedido de craft", cofre_aprovar: "Aprovar retiradas e movimentos do cofre", cofre_conferir: "Fazer conferência periódica do cofre", loot_registrar: "Lançar loot de raid", loot_aprovar: "Aprovar divisão de loot", calendario_gerenciar: "Criar eventos do clã", wipe_gerenciar: "Gerenciar calendário de wipe e funções", defesa_gerenciar: "Escala de plantão e registro de raids", battle_gerenciar: "Registrar Clan Battle", aliancas_gerenciar: "Registrar alianças e acordos", upkeep_gerenciar: "Definir e aprovar meta de upkeep", sucessao_gerenciar: "Definir segundo em comando e registrar decisões", recrutamento_gerenciar: "Gerenciar vagas e candidaturas", blacklist_consultar: "Consultar a blacklist central", blacklist_registrar: "Registrar ocorrência na blacklist central", config_cla: "Ligar/desligar módulos e mudar tema/config do clã" };

export function criarDemo(site) {
  const CLA = uid();
  const U = { lider: uid(), membro: uid(), seguidor: uid() };
  const pat = (ordem, nome, sup = false) => ({ id: uid(), cla_id: CLA, nome, ordem, lider_supremo: sup, ativa: true, cor: null });
  const patentes = [pat(1, "Líder", true), pat(2, "Vice-líder"), pat(3, "Conselheiro"), pat(4, "Comandante"), pat(5, "Oficial"), pat(6, "Recrutador"), pat(7, "Tesoureiro"), pat(8, "Veterano"), pat(9, "Membro"), pat(10, "Farmer"), pat(11, "Recruta")];
  const P = Object.fromEntries(patentes.map((p) => [p.nome, p.id]));
  const pp = [];
  for (const k of PERMS_TODAS.filter((k) => k !== "config_cla")) pp.push({ patente_id: P["Vice-líder"], permissao: k, cla_id: CLA });
  for (const k of ["membros_ver", "codigos_gerar", "aprovacoes_membros", "farm_aprovar_entregas", "cofre_ver", "cofre_registrar", "loot_registrar", "defesa_gerenciar"]) pp.push({ patente_id: P.Oficial, permissao: k, cla_id: CLA });
  for (const k of ["membros_ver", "cofre_registrar"]) pp.push({ patente_id: P.Membro, permissao: k, cla_id: CLA });

  const mem = (nick, id_oxide, patente, status, extra = {}) => ({ id: uid(), cla_id: CLA, user_id: null, id_oxide, nick, patente_id: P[patente], status, grupo: "casual", idade: null, alt_de: null, lider_supremo: false, entrou_em: diasAtras(40).slice(0, 10), saiu_em: null, criado_em: diasAtras(40), ...extra });
  const membros = [
    mem("SkullOfDeath", "48213377", "Líder", "ativo", { user_id: U.lider, lider_supremo: true, grupo: "elite", idade: 27, entrou_em: "2025-03-02" }),
    mem("Ceifador_BR", "51200981", "Vice-líder", "ativo", { grupo: "elite" }),
    mem("Nyx", "39911022", "Oficial", "ativo"),
    mem("TatuBola", "77120455", "Membro", "ativo", { user_id: U.membro, idade: 19 }),
    mem("Pedrinho Farmador do Norte", "60234411", "Farmer", "ativo"),
    mem("Kraken", "88123001", "Membro", "em_teste"),
    mem("Zé Ninguém", "11220033", "Recruta", "aguardando"),
    mem("Fantasma", "90001112", "Membro", "saiu", { saiu_em: diasAtras(9).slice(0, 10) }),
  ];
  const M = Object.fromEntries(membros.map((m) => [m.nick, m.id]));
  const recursos = [
    { id: uid(), cla_id: CLA, chave: "pedra", nome: "Pedra", icone: "icone-pedra.png", ativo: true, ordem: 1 },
    { id: uid(), cla_id: CLA, chave: "madeira", nome: "Madeira", icone: "icone-madeira.png", ativo: true, ordem: 2 },
    { id: uid(), cla_id: CLA, chave: "enxofre", nome: "Enxofre", icone: "icone-sulfur.png", ativo: true, ordem: 3 },
  ];
  const R = Object.fromEntries(recursos.map((r) => [r.nome, r.id]));
  const ent = (nick, itens, status, d, extra = {}) => ({ id: uid(), cla_id: CLA, membro_id: M[nick], nick, itens, status, print_path: null, print_hash: null, print_repetido: false, criado_em: diasAtras(0, 2 + d), motivo: null, corrige_id: null, ...extra });

  const db = {
    clas: [{ id: CLA, slug: site.slug, nome: "Clã Lobo", tag: "LOBO", tema: { fundo: "#070708", superficie: "#141416", texto: "#F2F2F4", destaque: "#077DFC", nome_curto: "Clã Lobo", logo: "logo.png", logo_claro: "logo-claro.png", logo_escuro: "logo-escuro.png" }, config: { meta_periodo: "semanal", dias_risco: 3, dias_inativo: 7, modulos: { cofre: true, loot: true, wipe: true, defesa: true, battle: true, aliancas: true, upkeep: true, sucessao: true, alts: true, calendario: true, recrutamento: true, ocr: true } } }],
    permissoes: PERMS_TODAS.map((k) => ({ chave: k, modulo: k.split("_")[0] === "dados" || k.split("_")[0] === "aprovacoes" || k.split("_")[0] === "codigos" ? "membros" : k.split("_")[0], descricao: DESCR[k] })),
    patentes, patente_permissoes: pp, membros,
    perfis: [
      { user_id: U.lider, cla_id: CLA, display_name: "SkullOfDeath", papel: "membro", completo_em: "2026-12-01" },
      { user_id: U.membro, cla_id: CLA, display_name: "TatuBola", papel: "membro", completo_em: "2026-12-01" },
      { user_id: U.seguidor, cla_id: CLA, display_name: "Visitante", papel: "seguidor", completo_em: "2026-12-01" },
    ],
    membros_nicks: [
      { membro_id: M.TatuBola, nick: "TatuBola", desde: diasAtras(5) },
      { membro_id: M.TatuBola, nick: "Tatu_Old", desde: diasAtras(40) },
    ],
    codigos_entrada: [
      { id: uid(), cla_id: CLA, codigo: "7F3A9C21", criado_em: diasAtras(0, 3), expira_em: new Date(Date.now() + 45 * 36e5).toISOString(), usado_por: null, usado_em: null, cancelado: false },
      { id: uid(), cla_id: CLA, codigo: "B2C4D6E8", criado_em: diasAtras(3), expira_em: diasAtras(1), usado_por: U.membro, usado_em: diasAtras(2), cancelado: false },
    ],
    pedidos_promocao: [
      { id: uid(), cla_id: CLA, user_id: uid(), id_oxide: "55667788", nick: "Lobo_Mau", print_path: "demo/print.jpg", ocr_nick: "Lobo_Mau", ocr_id: "55667788", ocr_confianca: 88, validacao: "pendente", validado_em: null, blacklist: null, status: "aberto", criado_em: diasAtras(0, 1) },
      { id: uid(), cla_id: CLA, user_id: uid(), id_oxide: "12398700", nick: "Traíra", print_path: "demo/print.jpg", ocr_nick: "Traira", ocr_id: "12398701", ocr_confianca: 74, validacao: "valido", validado_em: diasAtras(0, 1), blacklist: { total: 2, confirmadas: 1, relatadas: 1, clas_distintos: 2, expiradas: 0, consultado_em: diasAtras(0, 1) }, status: "aberto", criado_em: diasAtras(1) },
    ],
    recursos,
    metas: [
      { id: uid(), cla_id: CLA, periodo: "semanal", recurso_id: R.Pedra, quantidade: 20000, grupo: "todos", vigente_desde: diasAtras(30).slice(0, 10) },
      { id: uid(), cla_id: CLA, periodo: "semanal", recurso_id: R.Madeira, quantidade: 15000, grupo: "todos", vigente_desde: diasAtras(30).slice(0, 10) },
      { id: uid(), cla_id: CLA, periodo: "semanal", recurso_id: R.Enxofre, quantidade: 5000, grupo: "elite", vigente_desde: diasAtras(30).slice(0, 10) },
    ],
    entregas: [
      ent("TatuBola", [{ recurso_id: R.Pedra, qtd: 6000 }, { recurso_id: R.Madeira, qtd: 4000 }], "aprovado", 2),
      ent("TatuBola", [{ recurso_id: R.Pedra, qtd: 3500 }], "pendente", 0),
      ent("TatuBola", [{ recurso_id: R.Madeira, qtd: 900 }], "recusado", 1, { motivo: "Print não mostra o baú do clã." }),
      ent("Nyx", [{ recurso_id: R.Pedra, qtd: 21000 }, { recurso_id: R.Madeira, qtd: 15500 }], "aprovado", 1),
      ent("Ceifador_BR", [{ recurso_id: R.Pedra, qtd: 12000 }], "aprovado", 3),
      ent("Kraken", [{ recurso_id: R.Pedra, qtd: 2000 }, { recurso_id: R.Enxofre, qtd: 800 }], "pendente", 0, { print_repetido: true, print_path: "demo/print.jpg" }),
      ent("Pedrinho Farmador do Norte", [{ recurso_id: R.Madeira, qtd: 7000 }], "pendente", 0, { print_path: "demo/print.jpg" }),
    ],
    ausencias: [{ membro_id: M["Zé Ninguém"], de: hoje(), ate: diasAtras(-5).slice(0, 10), motivo: "Viagem" }],
    cofre_movimentos: [
      { id: uid(), cla_id: CLA, tipo: "deposito", item: "C4", qtd: 6, motivo: "Loot da raid de sábado", membro_id: M.Nyx, criado_em: diasAtras(2), status: "aprovado", print_repetido: false },
      { id: uid(), cla_id: CLA, tipo: "deposito", item: "Rifle AK", qtd: 2, motivo: null, membro_id: M.Ceifador_BR, criado_em: diasAtras(3), status: "aprovado", print_repetido: false },
      { id: uid(), cla_id: CLA, tipo: "retirada", item: "C4", qtd: 2, motivo: "Raid na base dos Lobos", membro_id: M.TatuBola, criado_em: diasAtras(0, 2), status: "pendente", print_repetido: false },
    ],
    cofre_conferencias: [], cofre_conferencia_itens: [],
    pedidos_craft: [{ id: uid(), cla_id: CLA, membro_id: M.TatuBola, item: "Colete blindado", qtd: 1, motivo: "Defesa", status: "aberto", criado_em: diasAtras(1), atualizado_em: diasAtras(1) }],
    raids_loot: [{ id: uid(), cla_id: CLA, data: diasAtras(1).slice(0, 10), alvo: "Base dos Lobos", obs: null, membro_id: M.Nyx, criado_em: diasAtras(1), status: "pendente", print_repetido: false }],
    raids_loot_participantes: [], raids_loot_itens: [], raids_loot_divisao: [],
    calendario_eventos: [{ id: uid(), cla_id: CLA, titulo: "Raid de domingo", descricao: "Todo mundo online às 20h.", tipo: "raid", local: "Servidor BR-2", inicio: new Date(Date.now() + 2 * 864e5).toISOString(), fim: null, cancelado: false, criado_por: M.SkullOfDeath }],
    calendario_presencas: [],
    wipes: [{ id: uid(), cla_id: CLA, servidor: "BR-2", quando: new Date(Date.now() + 6 * 864e5).toISOString(), obs: "Base nova perto do rio.", cancelado: false, criado_por: M.SkullOfDeath, criado_em: diasAtras(2) }],
    wipes_confirmacoes: [], funcoes_wipe: [],
    plantoes: [], raids_registro: [], presencas: [],
    batalhas: [], batalha_pontos: [],
    aliancas: [{ id: uid(), cla_id: CLA, nome_cla: "Lobos do Norte", tag: "LDN", contato: "Lobão no jogo", obs: null, status: "ativa", criado_por: M.SkullOfDeath, criado_em: diasAtras(20) }],
    aliancas_acordos: [],
    upkeep_metas: [{ id: uid(), cla_id: CLA, recurso: "Metal", quantidade: 3000, periodo: "semana", vigente_desde: diasAtras(10).slice(0, 10), ativa: true, criado_em: diasAtras(10) }],
    upkeep_contribuicoes: [],
    sucessao: [{ id: uid(), cla_id: CLA, membro_id: M.Ceifador_BR, motivo: "Mais tempo de clã", definido_por: M.SkullOfDeath, desde: diasAtras(15), ate: null, ativo: true }],
    decisoes_lideranca: [],
    vagas: [{ id: uid(), cla_id: CLA, titulo: "Farmer de madeira", descricao: "Online à noite, 3x por semana.", requisitos: "Nível 30+", aberta: true, criada_em: diasAtras(4) }],
    candidaturas: [{ id: uid(), cla_id: CLA, vaga_id: null, nick: "NovatoBR", id_oxide: "33445566", mensagem: "Jogo todo dia depois das 19h.", contato: "Discord novato#1234", status: "nova", criado_em: diasAtras(0, 5) }],
  };

  // ---------- sessão ----------
  const chave = "demo-persona";
  let persona = new URLSearchParams(location.search).get("como") || sessionStorage.getItem(chave) || "anon";
  if (!["anon", "seguidor", "membro", "lider", "novo"].includes(persona)) persona = "anon";
  let ouvinte = null;
  const sessaoDe = (p) => p === "anon" ? null : { user: { id: p === "novo" ? (U.novo ||= uid()) : U[p], email: `${p}@demo.local`, user_metadata: { nome: p === "novo" ? "Novato" : p } }, access_token: "demo" };
  const eu = () => sessaoDe(persona)?.user.id;
  const meuMembro = () => db.membros.find((m) => m.user_id === eu() && m.status !== "saiu");
  const tem = (k) => {
    const m = meuMembro();
    if (!m) return false;
    if (m.lider_supremo) return true;
    return db.patente_permissoes.some((x) => x.patente_id === m.patente_id && x.permissao === k);
  };
  const exigir = (k) => { if (k && !tem(k)) throw new Error("sem permissão"); };
  const trocar = (p) => { persona = p; sessionStorage.setItem(chave, p); ouvinte?.("SIGNED_IN", sessaoDe(p)); };

  // ---------- views ----------
  const patNome = (id) => db.patentes.find((p) => p.id === id);
  const views = {
    membros_publico: () => {
      const m = meuMembro();
      if (!m) return [];
      return db.membros.filter((x) => x.user_id === eu() || tem("membros_ver")).map((x) => ({
        id: x.id, cla_id: x.cla_id, nick: x.nick, patente_id: x.patente_id, patente: patNome(x.patente_id)?.nome || null, patente_ordem: patNome(x.patente_id)?.ordem ?? 99,
        status: x.status, grupo: x.grupo, entrou_em: x.entrou_em, alt_de: x.alt_de, lider_supremo: x.lider_supremo,
        id_oxide: x.user_id === eu() || tem("dados_sensiveis_ver") ? x.id_oxide : null,
      }));
    },
    membros: () => db.membros.filter((x) => x.user_id === eu() || tem("dados_sensiveis_ver")),
    perfis: () => db.perfis.filter((p) => p.user_id === eu() || tem("aprovacoes_membros")),
    pedidos_promocao: () => db.pedidos_promocao.filter((p) => p.user_id === eu() || tem("aprovacoes_membros")).map(({ blacklist, ...resto }) => resto),
    pedidos_promocao_lideranca: () => (tem("aprovacoes_membros") ? db.pedidos_promocao : []),
    calendario_resumo: () => db.calendario_eventos.map((e) => {
      const ps = db.calendario_presencas.filter((p) => p.evento_id === e.id);
      return { ...e, vou: ps.filter((p) => p.resposta === "vou").length, talvez: ps.filter((p) => p.resposta === "talvez").length, nao_vou: ps.filter((p) => p.resposta === "nao_vou").length, minha_resposta: ps.find((p) => p.membro_id === meuMembro()?.id)?.resposta || null };
    }),
    loot_divisao_atual: () => {
      const max = {};
      for (const d of db.raids_loot_divisao) max[d.raid_id] = Math.max(max[d.raid_id] || 0, d.versao);
      return db.raids_loot_divisao.filter((d) => d.versao === max[d.raid_id]);
    },
  };

  function aplicar(linhas, { filtros = [], ordem = [], limite, um }) {
    let r = linhas.slice();
    for (const [col, op, val] of filtros) {
      r = r.filter((x) => {
        const v = x[col];
        switch (op) {
          case "eq": return String(v) === String(val);
          case "neq": return String(v) !== String(val);
          case "in": return val.map(String).includes(String(v));
          case "is": return val === null ? v === null || v === undefined : v === val;
          case "gte": return v >= val;
          case "lte": return v <= val;
          case "gt": return v > val;
          case "lt": return v < val;
          default: return true;
        }
      });
    }
    for (const [col, asc] of ordem.slice().reverse()) r.sort((a, b) => (a[col] > b[col] ? 1 : a[col] < b[col] ? -1 : 0) * (asc === false ? -1 : 1));
    if (limite) r = r.slice(0, limite);
    return um ? r[0] || null : r;
  }

  const atraso = (v) => new Promise((ok) => setTimeout(() => ok(structuredClone(v)), 120));
  const nickDe = (id) => db.membros.find((m) => m.id === id)?.nick || "?";

  // ---------- farm (forma assumida até a 0002 existir) ----------
  function inicioPeriodo(periodo) {
    const d = new Date();
    d.setHours(0, 0, 0, 0);
    if (periodo === "semana") d.setDate(d.getDate() - ((d.getDay() + 6) % 7));
    return d.toISOString();
  }
  function situacaoDe(membroId) {
    const periodo = db.clas[0].config.meta_periodo === "diaria" ? "diaria" : "semanal";
    const ini = inicioPeriodo(periodo === "diaria" ? "dia" : "semana");
    const membro = db.membros.find((m) => m.id === membroId);
    const metas = db.metas.filter((m) => m.periodo === periodo && (m.grupo === "todos" || m.grupo === membro?.grupo));
    const minhas = db.entregas.filter((e) => e.membro_id === membroId && e.criado_em >= ini);
    const soma = (st, rid) => minhas.filter((e) => e.status === st).flatMap((e) => e.itens).filter((i) => i.recurso_id === rid).reduce((s, i) => s + i.qtd, 0);
    const itens = metas.map((m) => {
      const feito = soma("aprovado", m.recurso_id);
      return { recurso_id: m.recurso_id, recurso: db.recursos.find((r) => r.id === m.recurso_id)?.nome, icone: db.recursos.find((r) => r.id === m.recurso_id)?.icone, meta: m.quantidade, feito, pendente: soma("pendente", m.recurso_id), falta: Math.max(0, m.quantidade - feito) };
    });
    return { periodo, inicio: ini, itens, meta: itens.reduce((s, i) => s + i.meta, 0), feito: itens.reduce((s, i) => s + i.feito, 0), falta: itens.reduce((s, i) => s + i.falta, 0), pendente: itens.reduce((s, i) => s + i.pendente, 0) };
  }
  function statusMembros() {
    return db.membros.filter((m) => m.status !== "saiu").map((m) => {
      const ult = db.entregas.filter((e) => e.membro_id === m.id && e.status === "aprovado").map((e) => e.criado_em).sort().pop() || null;
      const dias = ult ? Math.floor((Date.now() - new Date(ult)) / 864e5) : 99;
      const aus = db.ausencias.find((a) => a.membro_id === m.id && a.ate >= hoje());
      const st = aus ? "ausente" : dias >= 7 ? "inativo" : dias >= 3 ? "risco" : "ativo";
      return { membro_id: m.id, nick: m.nick, grupo: m.grupo, status: st, ultima_entrega: ult ? ult.slice(0, 10) : null, dias_sem_entrega: ult ? dias : null, ausente_ate: aus?.ate || null };
    });
  }

  const rpcs = {
    entrar_no_cla: ({ p_slug, p_nome }) => {
      if (!db.perfis.find((p) => p.user_id === eu())) db.perfis.push({ user_id: eu(), cla_id: CLA, display_name: p_nome, papel: "seguidor" });
      return CLA;
    },
    completar_perfil: ({ p_nome, p_nick, p_contato }) => {
      const p = db.perfis.find((x) => x.user_id === eu());
      Object.assign(p, { display_name: p_nome, nick_jogo: p_nick, contato: p_contato, completo_em: new Date().toISOString() });
      return null;
    },
    minhas_permissoes: () => (meuMembro() ? PERMS_TODAS.filter(tem) : []),
    gerar_codigo_entrada: () => {
      exigir("codigos_gerar");
      const c = Math.random().toString(16).slice(2, 10).toUpperCase();
      db.codigos_entrada.unshift({ id: uid(), cla_id: CLA, codigo: c, criado_em: agora(), expira_em: new Date(Date.now() + 48 * 36e5).toISOString(), usado_por: null, usado_em: null, cancelado: false });
      return c;
    },
    pedir_promocao: (a) => {
      const c = db.codigos_entrada.find((x) => x.codigo === a.p_codigo && !x.usado_por && x.expira_em > agora());
      if (!c) throw new Error("código inválido, usado ou vencido");
      if (db.pedidos_promocao.some((p) => p.user_id === eu() && p.status === "aberto")) throw new Error("já existe pedido aberto");
      c.usado_por = eu(); c.usado_em = agora();
      const id = uid();
      db.pedidos_promocao.push({ id, cla_id: CLA, user_id: eu(), id_oxide: a.p_id_oxide, nick: a.p_nick, print_path: a.p_print_path, ocr_nick: a.p_ocr_nick, ocr_id: a.p_ocr_id, ocr_confianca: a.p_ocr_confianca, validacao: "pendente", blacklist: null, status: "aberto", criado_em: agora() });
      return id;
    },
    decidir_promocao: ({ p_pedido, p_aprovar, p_patente, p_motivo }) => {
      exigir("aprovacoes_membros");
      const p = db.pedidos_promocao.find((x) => x.id === p_pedido);
      if (!p || p.status !== "aberto") throw new Error("pedido não está aberto");
      if (!p_aprovar) { p.status = "recusado"; p.motivo = p_motivo; return null; }
      if (p.validacao !== "valido") throw new Error("ID ainda não validado no Oxide");
      const m = mem(p.nick, p.id_oxide, "Recruta", "em_teste", { user_id: p.user_id, patente_id: p_patente });
      db.membros.push(m);
      p.status = "aprovado";
      return m.id;
    },
    editar_ficha: (a) => {
      const m = db.membros.find((x) => x.id === a.p_membro);
      if (!m) throw new Error("ficha não encontrada");
      if (m.lider_supremo) throw new Error("líder supremo não pode ser alterado");
      if (a.p_patente) exigir("membros_patentes");
      if (a.p_nick || a.p_status || a.p_grupo || a.p_idade) exigir("membros_gerenciar");
      if (a.p_nick && a.p_nick !== m.nick) db.membros_nicks.unshift({ membro_id: m.id, nick: a.p_nick, desde: agora() });
      Object.assign(m, Object.fromEntries(Object.entries({ nick: a.p_nick, status: a.p_status, grupo: a.p_grupo, idade: a.p_idade, patente_id: a.p_patente, alt_de: a.p_alt_de }).filter(([, v]) => v !== null && v !== undefined)));
    },
    salvar_permissoes_patente: ({ p_patente, p_permissoes }) => {
      exigir("patentes_gerenciar");
      db.patente_permissoes = db.patente_permissoes.filter((x) => x.patente_id !== p_patente).concat(p_permissoes.map((k) => ({ patente_id: p_patente, permissao: k, cla_id: CLA })));
    },
    pendencias_modulos: () => {
      const out = [];
      const euM = meuMembro()?.id;
      if (tem("cofre_aprovar")) {
        db.cofre_movimentos.filter((m) => m.status === "pendente" && m.membro_id !== euM).forEach((m) => out.push({ area: "cofre_movimento", ref_id: m.id, titulo: `${m.tipo === "retirada" ? "Retirada" : "Depósito"}: ${m.qtd} ${m.item}`, detalhe: m.motivo, membro_id: m.membro_id, nick: nickDe(m.membro_id), criado_em: m.criado_em }));
        db.pedidos_craft.filter((c) => c.status === "aberto").forEach((c) => out.push({ area: "pedido_craft", ref_id: c.id, titulo: `Craft: ${c.qtd} ${c.item}`, detalhe: c.motivo, membro_id: c.membro_id, nick: nickDe(c.membro_id), criado_em: c.criado_em }));
      }
      if (tem("loot_aprovar")) db.raids_loot.filter((r) => r.status === "pendente" && r.membro_id !== euM).forEach((r) => out.push({ area: "loot", ref_id: r.id, titulo: `Loot: ${r.alvo}`, detalhe: r.obs, membro_id: r.membro_id, nick: nickDe(r.membro_id), criado_em: r.criado_em }));
      if (tem("recrutamento_gerenciar")) db.candidaturas.filter((c) => ["nova", "em_analise"].includes(c.status)).forEach((c) => out.push({ area: "candidatura", ref_id: c.id, titulo: `Candidatura: ${c.nick}`, detalhe: c.mensagem, membro_id: null, nick: c.nick, criado_em: c.criado_em }));
      return out;
    },
    fila_lider: () => {
      const out = rpcs.pendencias_modulos();
      if (tem("aprovacoes_membros")) db.pedidos_promocao.filter((p) => p.status === "aberto").forEach((p) => out.unshift({ area: "promocao", ref_id: p.id, titulo: `Entrada: ${p.nick}`, detalhe: null, membro_id: null, nick: p.nick, criado_em: p.criado_em }));
      if (tem("farm_aprovar_entregas")) db.entregas.filter((e) => e.status === "pendente").forEach((e) => out.unshift({ area: "entrega", ref_id: e.id, titulo: `Entrega de ${e.nick}`, detalhe: e.itens.map((i) => `${i.qtd} ${db.recursos.find((r) => r.id === i.recurso_id)?.nome}`).join(", "), membro_id: e.membro_id, nick: e.nick, criado_em: e.criado_em }));
      return out;
    },
    // farm
    minha_situacao: () => situacaoDe(meuMembro()?.id),
    ranking: ({ p_periodo }) => {
      const ini = inicioPeriodo(p_periodo === "dia" ? "dia" : "semana");
      const tot = {}, por = {}, ult = {};
      for (const e of db.entregas.filter((e) => e.status === "aprovado" && e.criado_em >= ini)) {
        tot[e.membro_id] = (tot[e.membro_id] || 0) + e.itens.reduce((s, i) => s + i.qtd, 0);
        if (!ult[e.membro_id] || e.criado_em > ult[e.membro_id]) ult[e.membro_id] = e.criado_em;
        for (const i of e.itens) { por[e.membro_id] ||= {}; por[e.membro_id][i.recurso_id] = (por[e.membro_id][i.recurso_id] || 0) + i.qtd; }
      }
      return db.membros.filter((m) => m.status !== "saiu").map((m) => {
        const itens = db.recursos.filter((r) => por[m.id]?.[r.id]).map((r) => ({ recurso_id: r.id, recurso: r.nome, icone: r.icone, qtd: por[m.id][r.id] }));
        return { membro_id: m.id, nick: m.nick, grupo: m.grupo, total: tot[m.id] || 0, itens };
      }).sort((a, b) => b.total - a.total || String(ult[a.membro_id] || "~").localeCompare(String(ult[b.membro_id] || "~"))).map((r, i) => ({ ...r, posicao: i + 1 }));
    },
    status_membros: () => { exigir(tem("relatorios_ver") ? "relatorios_ver" : "membros_gerenciar"); return statusMembros(); },
    texto_cobranca: ({ p_membro }) => {
      const s = situacaoDe(p_membro);
      return `Fala, ${nickDe(p_membro)}! Faltam ${s.itens.filter((i) => i.falta).map((i) => `${i.falta} de ${i.recurso}`).join(", ") || "0"} para fechar a meta da semana. Manda o print da entrega no site do clã.`;
    },
    virada_semana_checklist: () => [
      { ordem: 1, chave: "entregas_pendentes", item: "Decidir entregas pendentes da semana passada", ok: !db.entregas.some((e) => e.status === "pendente"), qtd: db.entregas.filter((e) => e.status === "pendente").length, detalhe: null },
      { ordem: 2, chave: "meta_definida", item: "Meta da semana nova definida", ok: true, qtd: db.metas.length, detalhe: null },
      { ordem: 3, chave: "cobrar", item: "Cobrar quem está em risco ou inativo", ok: false, qtd: statusMembros().filter((m) => ["risco", "inativo"].includes(m.status)).length, detalhe: "Use os textos de cobrança" },
    ],
    avisar_ausencia: ({ p_de, p_ate, p_motivo }) => { db.ausencias.push({ membro_id: meuMembro().id, de: p_de, ate: p_ate, motivo: p_motivo }); return uid(); },
    registrar_entrega: ({ p_itens, p_print_path, p_print_hash }) => {
      const m = meuMembro();
      const repetido = !!p_print_hash && db.entregas.some((e) => e.print_hash === p_print_hash);
      const id = uid();
      db.entregas.push({ id, cla_id: CLA, membro_id: m.id, nick: m.nick, itens: p_itens, status: "pendente", print_path: p_print_path, print_hash: p_print_hash, print_repetido: repetido, criado_em: agora(), motivo: null, corrige_id: null });
      return id;
    },
    corrigir_entrega: ({ p_entrega, p_itens, p_motivo }) => {
      const v = db.entregas.find((e) => e.id === p_entrega);
      if (!v) throw new Error("entrega não encontrada");
      if (v.status === "aprovado") throw new Error("entrega aprovada: pede para um oficial corrigir");
      v.status = "anulado";
      const id = uid();
      db.entregas.push({ ...v, id, itens: p_itens, status: "pendente", criado_em: agora(), corrige_id: v.id, motivo: p_motivo });
      return id;
    },
    decidir_entrega: ({ p_entrega, p_aprovar, p_motivo }) => {
      exigir("farm_aprovar_entregas");
      const e = db.entregas.find((x) => x.id === p_entrega);
      if (!e || e.status !== "pendente") throw new Error("entrega não está pendente");
      e.status = p_aprovar ? "aprovado" : "recusado";
      e.motivo = p_motivo;
    },
    metas_atuais: () => db.metas.map((m) => ({ meta_id: m.id, recurso_id: m.recurso_id, recurso: db.recursos.find((r) => r.id === m.recurso_id)?.nome, icone: null, grupo: m.grupo, periodo: m.periodo, quantidade: m.quantidade, vigente_desde: m.vigente_desde })),
    definir_meta: (a) => {
      exigir("farm_metas");
      const ex = db.metas.find((m) => m.recurso_id === a.p_recurso_id && m.periodo === a.p_periodo && m.grupo === (a.p_grupo || "todos"));
      if (ex) ex.quantidade = a.p_quantidade; else db.metas.push({ id: uid(), cla_id: CLA, periodo: a.p_periodo, recurso_id: a.p_recurso_id, quantidade: a.p_quantidade, grupo: a.p_grupo || "todos", vigente_desde: a.p_vigente_desde || hoje() });
    },
    salvar_recurso: (a) => {
      exigir("farm_metas");
      if (a.p_id) Object.assign(db.recursos.find((r) => r.id === a.p_id), { nome: a.p_nome, ativo: a.p_ativo });
      else db.recursos.push({ id: uid(), cla_id: CLA, chave: a.p_nome.toLowerCase(), nome: a.p_nome, icone: a.p_icone, ativo: true, ordem: db.recursos.length + 1 });
    },
    // cofre
    cofre_saldo: () => {
      const s = {};
      for (const m of db.cofre_movimentos.filter((m) => m.status === "aprovado")) {
        const k = m.item.toLowerCase();
        s[k] ||= { item: m.item, saldo: 0, ultima_movimentacao: m.criado_em };
        s[k].saldo += m.tipo === "deposito" ? m.qtd : -m.qtd;
        if (m.criado_em > s[k].ultima_movimentacao) s[k].ultima_movimentacao = m.criado_em;
      }
      return Object.values(s);
    },
    registrar_movimento_cofre: (a) => { exigir("cofre_registrar"); const id = uid(); db.cofre_movimentos.unshift({ id, cla_id: CLA, tipo: a.p_tipo, item: a.p_item, qtd: a.p_qtd, motivo: a.p_motivo, print_path: a.p_print_path, print_hash: a.p_print_hash, print_repetido: false, membro_id: meuMembro().id, criado_em: agora(), status: "pendente" }); return id; },
    decidir_movimento_cofre: ({ p_mov, p_aprovar, p_motivo }) => { exigir("cofre_aprovar"); const m = db.cofre_movimentos.find((x) => x.id === p_mov); if (m.membro_id === meuMembro().id) throw new Error("quem lançou não decide o próprio movimento"); m.status = p_aprovar ? "aprovado" : "recusado"; m.motivo_decisao = p_motivo; },
    anular_movimento_cofre: ({ p_mov, p_motivo }) => { const m = db.cofre_movimentos.find((x) => x.id === p_mov); m.status = "anulado"; m.motivo_decisao = p_motivo; },
    registrar_conferencia: ({ p_itens, p_obs }) => { exigir("cofre_conferir"); const id = uid(); const saldo = rpcs.cofre_saldo(); let div = 0; for (const i of p_itens) { const s = saldo.find((x) => x.item.toLowerCase() === i.item.toLowerCase())?.saldo || 0; if (s !== i.qtd) div++; db.cofre_conferencia_itens.push({ conferencia_id: id, item: i.item, contado: i.qtd, saldo_sistema: s, divergencia: i.qtd - s }); } db.cofre_conferencias.unshift({ id, membro_id: meuMembro().id, obs: p_obs, total_divergencias: div, status: "registrada", criado_em: agora() }); return id; },
    pedir_craft: (a) => { const id = uid(); db.pedidos_craft.unshift({ id, membro_id: meuMembro().id, item: a.p_item, qtd: a.p_qtd, motivo: a.p_motivo, status: "aberto", criado_em: agora(), atualizado_em: agora() }); return id; },
    atualizar_craft: ({ p_pedido, p_status }) => { db.pedidos_craft.find((c) => c.id === p_pedido).status = p_status; },
    // loot
    registrar_loot: (a) => { exigir("loot_registrar"); const id = uid(); db.raids_loot.unshift({ id, cla_id: CLA, data: a.p_data, alvo: a.p_alvo, obs: a.p_obs, membro_id: meuMembro().id, criado_em: agora(), status: "pendente", print_repetido: false }); a.p_participantes.forEach((m) => db.raids_loot_participantes.push({ raid_id: id, membro_id: m })); a.p_itens.forEach((i) => db.raids_loot_itens.push({ raid_id: id, item: i.item, qtd: i.qtd })); return id; },
    dividir_loot: ({ p_raid, p_divisao }) => { const v = Math.max(0, ...db.raids_loot_divisao.filter((d) => d.raid_id === p_raid).map((d) => d.versao)) + 1; p_divisao.forEach((d) => db.raids_loot_divisao.push({ raid_id: p_raid, versao: v, membro_id: d.membro_id, item: d.item, qtd: d.qtd, criado_em: agora() })); return v; },
    decidir_loot: ({ p_raid, p_aprovar }) => { exigir("loot_aprovar"); db.raids_loot.find((r) => r.id === p_raid).status = p_aprovar ? "aprovado" : "recusado"; },
    anular_loot: ({ p_raid }) => { db.raids_loot.find((r) => r.id === p_raid).status = "anulado"; },
    // calendário
    criar_evento_cla: (a) => { exigir("calendario_gerenciar"); const id = uid(); db.calendario_eventos.push({ id, cla_id: CLA, titulo: a.p_titulo, descricao: a.p_descricao, tipo: a.p_tipo || "outro", local: a.p_local, inicio: a.p_inicio, fim: a.p_fim, cancelado: false }); return id; },
    cancelar_evento_cla: ({ p_evento, p_motivo }) => { const e = db.calendario_eventos.find((x) => x.id === p_evento); e.cancelado = true; e.motivo_cancelamento = p_motivo; },
    confirmar_presenca: ({ p_evento, p_resposta }) => { db.calendario_presencas = db.calendario_presencas.filter((p) => !(p.evento_id === p_evento && p.membro_id === meuMembro().id)); db.calendario_presencas.push({ evento_id: p_evento, membro_id: meuMembro().id, resposta: p_resposta, atualizado_em: agora() }); },
    // wipe
    criar_wipe: (a) => { exigir("wipe_gerenciar"); const id = uid(); db.wipes.push({ id, cla_id: CLA, servidor: a.p_servidor, quando: a.p_quando, obs: a.p_obs, cancelado: false, criado_em: agora() }); return id; },
    cancelar_wipe: ({ p_wipe, p_motivo }) => { const w = db.wipes.find((x) => x.id === p_wipe); w.cancelado = true; w.motivo_cancelamento = p_motivo; },
    confirmar_volta_wipe: ({ p_wipe, p_resposta, p_obs }) => { db.wipes_confirmacoes = db.wipes_confirmacoes.filter((c) => !(c.wipe_id === p_wipe && c.membro_id === meuMembro().id)); db.wipes_confirmacoes.push({ wipe_id: p_wipe, membro_id: meuMembro().id, resposta: p_resposta, obs: p_obs, atualizado_em: agora() }); },
    definir_funcao_wipe: (a) => { exigir("wipe_gerenciar"); const id = uid(); db.funcoes_wipe.push({ id, wipe_id: a.p_wipe, membro_id: a.p_membro, funcao: a.p_funcao, obs: a.p_obs, ativa: true, criado_em: agora() }); return id; },
    encerrar_funcao_wipe: ({ p_funcao }) => { db.funcoes_wipe.find((f) => f.id === p_funcao).ativa = false; },
    // defesa
    criar_plantao: (a) => { exigir("defesa_gerenciar"); const id = uid(); db.plantoes.push({ id, membro_id: a.p_membro, inicio: a.p_inicio, fim: a.p_fim, obs: a.p_obs, cancelado: false, criado_em: agora() }); return id; },
    cancelar_plantao: ({ p_plantao, p_motivo }) => { const p = db.plantoes.find((x) => x.id === p_plantao); p.cancelado = true; p.motivo_cancelamento = p_motivo; },
    registrar_raid_defesa: (a) => { exigir("defesa_gerenciar"); const id = uid(); db.raids_registro.unshift({ id, tipo: a.p_tipo, quando: a.p_quando, contra: a.p_contra, resultado: a.p_resultado, obs: a.p_obs, registrado_por: meuMembro().id, criado_em: agora(), anulada: false, print_repetido: false }); return id; },
    anular_raid_defesa: ({ p_raid, p_motivo }) => { const r = db.raids_registro.find((x) => x.id === p_raid); r.anulada = true; r.motivo_anulacao = p_motivo; },
    registrar_presenca_defesa: (a) => { exigir("defesa_gerenciar"); const id = uid(); db.presencas.push({ id, membro_id: a.p_membro, plantao_id: a.p_plantao, raid_id: a.p_raid, presente: a.p_presente, obs: a.p_obs, em: agora() }); return id; },
    // battle
    registrar_batalha: (a) => { exigir("battle_gerenciar"); const id = uid(); db.batalhas.unshift({ id, quando: a.p_quando, adversario: a.p_adversario, resultado: a.p_resultado, obs: a.p_obs, registrado_por: meuMembro().id, criado_em: agora(), status: "valida", print_repetido: false }); (a.p_pontos || []).forEach((p) => db.batalha_pontos.push({ batalha_id: id, membro_id: p.membro_id, pontos: p.pontos, recompensa: p.recompensa })); return id; },
    anular_batalha: ({ p_batalha, p_motivo }) => { const b = db.batalhas.find((x) => x.id === p_batalha); b.status = "anulada"; b.motivo_anulacao = p_motivo; },
    battle_ranking: () => { const t = {}; for (const p of db.batalha_pontos) { const b = db.batalhas.find((x) => x.id === p.batalha_id); if (b?.status !== "valida") continue; t[p.membro_id] ||= { membro_id: p.membro_id, nick: nickDe(p.membro_id), batalhas: 0, pontos: 0 }; t[p.membro_id].batalhas++; t[p.membro_id].pontos += p.pontos; } return Object.values(t).sort((a, b) => b.pontos - a.pontos); },
    // alianças
    registrar_alianca: (a) => { exigir("aliancas_gerenciar"); const id = uid(); db.aliancas.push({ id, nome_cla: a.p_nome_cla, tag: a.p_tag, contato: a.p_contato, obs: a.p_obs, status: "ativa", criado_em: agora() }); return id; },
    mudar_status_alianca: ({ p_alianca, p_status }) => { db.aliancas.find((x) => x.id === p_alianca).status = p_status; },
    registrar_acordo: (a) => { exigir("aliancas_gerenciar"); const id = uid(); db.aliancas_acordos.push({ id, alianca_id: a.p_alianca, texto: a.p_texto, vigencia_inicio: a.p_inicio || hoje(), vigencia_fim: a.p_fim, status: "vigente", criado_em: agora() }); return id; },
    mudar_status_acordo: ({ p_acordo, p_status }) => { db.aliancas_acordos.find((x) => x.id === p_acordo).status = p_status; },
    // upkeep
    upkeep_situacao: () => db.upkeep_metas.filter((m) => m.ativa).map((m) => { const cs = db.upkeep_contribuicoes.filter((c) => c.meta_id === m.id); const feito = cs.filter((c) => c.status === "aprovado").reduce((s, c) => s + c.qtd, 0); return { meta_id: m.id, recurso: m.recurso, quantidade: m.quantidade, periodo: m.periodo, inicio_periodo: inicioPeriodo("semana"), feito, falta: Math.max(0, m.quantidade - feito), pendente: cs.filter((c) => c.status === "pendente").reduce((s, c) => s + c.qtd, 0) }; }),
    definir_meta_upkeep: (a) => { exigir("upkeep_gerenciar"); db.upkeep_metas.filter((m) => m.recurso.toLowerCase() === a.p_recurso.toLowerCase() && m.ativa).forEach((m) => { m.ativa = false; }); const id = uid(); db.upkeep_metas.push({ id, recurso: a.p_recurso, quantidade: a.p_quantidade, periodo: a.p_periodo, vigente_desde: a.p_vigente_desde || hoje(), ativa: true, criado_em: agora() }); return id; },
    encerrar_meta_upkeep: ({ p_meta }) => { db.upkeep_metas.find((m) => m.id === p_meta).ativa = false; },
    contribuir_upkeep: (a) => { const id = uid(); db.upkeep_contribuicoes.unshift({ id, meta_id: a.p_meta, membro_id: meuMembro().id, qtd: a.p_qtd, obs: a.p_obs, criado_em: agora(), status: "pendente", print_repetido: false }); return id; },
    decidir_upkeep: ({ p_contribuicao, p_aprovar }) => { exigir("upkeep_gerenciar"); db.upkeep_contribuicoes.find((c) => c.id === p_contribuicao).status = p_aprovar ? "aprovado" : "recusado"; },
    anular_upkeep: ({ p_contribuicao }) => { db.upkeep_contribuicoes.find((c) => c.id === p_contribuicao).status = "anulado"; },
    // sucessão
    definir_segundo_comando: ({ p_membro, p_motivo }) => { exigir("sucessao_gerenciar"); db.sucessao.forEach((s) => { s.ativo = false; s.ate = agora(); }); const id = uid(); db.sucessao.push({ id, membro_id: p_membro, motivo: p_motivo, desde: agora(), ate: null, ativo: true }); return id; },
    registrar_decisao: (a) => { exigir("sucessao_gerenciar"); const id = uid(); db.decisoes_lideranca.unshift({ id, titulo: a.p_titulo, texto: a.p_texto, registrado_por: meuMembro().id, criado_em: agora(), status: "valida", corrige_id: a.p_corrige }); return id; },
    anular_decisao: ({ p_decisao, p_motivo }) => { const d = db.decisoes_lideranca.find((x) => x.id === p_decisao); d.status = "anulada"; d.motivo_anulacao = p_motivo; },
    // alts
    vincular_alt: ({ p_alt, p_principal }) => { exigir("membros_gerenciar"); db.membros.find((m) => m.id === p_alt).alt_de = p_principal; },
    desvincular_alt: ({ p_alt }) => { exigir("membros_gerenciar"); db.membros.find((m) => m.id === p_alt).alt_de = null; },
    // recrutamento
    vagas_abertas: () => db.vagas.filter((v) => v.aberta).map(({ id, titulo, descricao, requisitos, criada_em }) => ({ id, titulo, descricao, requisitos, criada_em })),
    candidatar: (a) => { if (!/^[0-9A-Z]{1,8}(-[0-9A-Z]{1,8}){0,5}$/.test((a.p_id_oxide || "").toUpperCase())) throw new Error("ID no Oxide inválido (só números)"); db.candidaturas.unshift({ id: uid(), vaga_id: a.p_vaga, nick: a.p_nick, id_oxide: a.p_id_oxide, mensagem: a.p_mensagem, contato: a.p_contato, status: "nova", criado_em: agora() }); return true; },
    criar_vaga: (a) => { exigir("recrutamento_gerenciar"); const id = uid(); db.vagas.unshift({ id, titulo: a.p_titulo, descricao: a.p_descricao, requisitos: a.p_requisitos, aberta: true, criada_em: agora() }); return id; },
    fechar_vaga: ({ p_vaga }) => { const v = db.vagas.find((x) => x.id === p_vaga); v.aberta = false; v.fechada_em = agora(); },
    decidir_candidatura: ({ p_candidatura, p_status, p_motivo }) => { exigir("recrutamento_gerenciar"); const c = db.candidaturas.find((x) => x.id === p_candidatura); c.status = p_status; c.motivo = p_motivo; },
  };

  const PRINT = "data:image/svg+xml;utf8," + encodeURIComponent('<svg xmlns="http://www.w3.org/2000/svg" width="360" height="200"><rect width="360" height="200" fill="#1c1c22"/><text x="20" y="60" fill="#efeae2" font-family="sans-serif" font-size="22">Lobo_Mau</text><text x="20" y="100" fill="#a7a198" font-family="sans-serif" font-size="18">ID: 55667788</text><text x="20" y="170" fill="#ff5c66" font-family="sans-serif" font-size="14">print de demonstração</text></svg>');

  return {
    sessao: async () => sessaoDe(persona),
    aoMudarSessao: (cb) => { ouvinte = cb; },
    entrarGoogle: async () => trocar("novo"),
    entrarEmail: async (email) => trocar(email.startsWith("lider") ? "lider" : email.startsWith("membro") ? "membro" : email.startsWith("novo") ? "novo" : "seguidor"),
    criarConta: async () => { trocar("novo"); return { precisaConfirmar: false }; },
    esqueciSenha: async () => {},
    sair: async () => { persona = "anon"; sessionStorage.setItem(chave, "anon"); },
    rpc: async (nome, args) => {
      if (!rpcs[nome]) throw new Error(`Could not find the function public.${nome}`);
      return atraso(rpcs[nome](args || {}));
    },
    ler: async (tabela, op = {}) => {
      const fonte = views[tabela] ? views[tabela]() : db[tabela];
      if (!fonte) throw new Error(`relation "${tabela}" does not exist`);
      if (tabela !== "clas" && !eu()) return atraso(op.um ? null : []);
      return atraso(aplicar(fonte, op));
    },
    atualizar: async (tabela, valores, filtros) => {
      if (tabela === "clas") exigir("config_cla");
      for (const linha of aplicar(db[tabela], { filtros })) Object.assign(linha, valores);
      return atraso(null);
    },
    enviarPrint: async (caminho) => atraso(caminho),
    urlPrint: async () => PRINT,
    funcao: async (nome, body) => {
      await atraso(null);
      if (nome === "promocao-validar") {
        exigir("aprovacoes_membros");
        const p = db.pedidos_promocao.find((x) => x.id === body.pedido_id);
        if (!p) throw new Error("pedido_nao_encontrado");
        p.validacao = "valido";
        p.blacklist ||= { total: 0, confirmadas: 0, relatadas: 0, clas_distintos: 0, expiradas: 0, consultado_em: agora() };
        return { pedido_id: p.id, validacao: p.validacao, blacklist: p.blacklist, pode_aprovar: true };
      }
      if (nome === "blacklist/consultar") {
        exigir("blacklist_consultar");
        if (body.id_oxide === "12398700") return { id_oxide: body.id_oxide, total: 2, confirmadas: 1, relatadas: 1, clas_distintos: 2, expiradas: 0, consultado_em: agora(), ocorrencias: [
          { id: uid(), tipo: "roubo_cofre", nivel: "confirmado", nick_na_epoca: "Traíra", descricao: "Esvaziou o cofre do clã na madrugada e saiu do clã.", qtd_provas: 3, cla_autor: "Clã Vermelho", criado_em: diasAtras(30), expira_em: diasAtras(-150), respostas: [] },
          { id: uid(), tipo: "traicao", nivel: "relatado", nick_na_epoca: "Traira_", descricao: "Passou a localização da base para o clã rival.", qtd_provas: 1, cla_autor: "Lobos do Norte", criado_em: diasAtras(10), expira_em: null, respostas: [{ texto: "Não fui eu, minha conta foi roubada.", status: "pendente", criado_em: diasAtras(8) }] }] };
        return { id_oxide: body.id_oxide, total: 0, confirmadas: 0, relatadas: 0, clas_distintos: 0, expiradas: 0, consultado_em: agora(), ocorrencias: [] };
      }
      if (nome === "blacklist/upload-url") return { path: `${CLA}/${uid()}.${body.extensao}`, signed_url: "about:blank", token: "demo" };
      if (nome === "blacklist/registrar") { exigir("blacklist_registrar"); return { ocorrencia_id: uid(), nivel: "relatado" }; }
      if (nome === "blacklist/responder") return { resposta_id: uid(), status: "pendente" };
      if (nome === "blacklist/provas") return { urls: [PRINT], expira_em_s: 300 };
      throw new Error("rota_inexistente");
    },
    enviarParaUrl: async () => {},
  };
}
