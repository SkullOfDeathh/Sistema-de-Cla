// Registro ÚNICO de navegação. Menu "Mais", barra inferior, títulos e guardas de rota derivam desta lista.
// Ids viram a rota (#id). Nunca renomear um id publicado; só rótulo/grupo/ordem.
//
// papel:     'publico' (sem login) | 'seguidor' (só seguidor) | 'membro' (padrão: membro do clã)
// permissao: lista de chaves — basta ter UMA (o banco checa de novo; o front só esconde)
// modulo:    chave em clas.config.modulos — desligado = some do menu e da rota
// barra:     posição na barra inferior por perfil ('membro' | 'lideranca'); máx. 4 + "Mais"
// badge:     contador mostrado no item (ver app.js → contadores)

export const NAVEGACAO = [
  // ---- seguidor ----
  { id: "inicio", rotulo: "Início", curto: "Início", grupo: "Clã", icone: "inicio", papel: "seguidor", tela: () => import("./telas/inicio.js") },
  { id: "codigo", rotulo: "Tenho um código", curto: "Código", grupo: "Clã", icone: "codigos", papel: "seguidor", tela: () => import("./telas/codigo.js") },

  // ---- farm (membro) ----
  { id: "hoje", rotulo: "Hoje e ranking", curto: "Hoje", grupo: "Farm", icone: "hoje", barra: { membro: 1, lideranca: 1 }, tela: () => import("./telas/hoje.js") },
  { id: "registrar", rotulo: "Registrar entrega", curto: "Registrar", grupo: "Farm", icone: "registrar", barra: { membro: 2, lideranca: 2 }, tela: () => import("./telas/registrar.js") },
  { id: "entregas", rotulo: "Minhas entregas", curto: "Entregas", grupo: "Farm", icone: "entregas", barra: { membro: 3 }, tela: () => import("./telas/entregas.js") },

  // ---- clã ----
  { id: "ficha", rotulo: "Minha ficha", curto: "Ficha", grupo: "Clã", icone: "ficha", barra: { membro: 4 }, tela: () => import("./telas/ficha.js") },
  { id: "fichas", rotulo: "Fichas do clã", curto: "Fichas", grupo: "Clã", icone: "fichas", permissao: ["membros_ver", "membros_gerenciar"], barra: { lideranca: 4 }, tela: () => import("./telas/fichas.js") },
  { id: "calendario", rotulo: "Calendário", curto: "Agenda", grupo: "Clã", icone: "calendario", modulo: "calendario", tela: () => import("./telas/calendario.js") },
  { id: "wipe", rotulo: "Wipe", curto: "Wipe", grupo: "Clã", icone: "wipe", modulo: "wipe", tela: () => import("./telas/wipe.js") },
  { id: "battle", rotulo: "Clan Battle", curto: "Battle", grupo: "Clã", icone: "battle", modulo: "battle", tela: () => import("./telas/battle.js") },
  { id: "defesa", rotulo: "Defesa e plantão", curto: "Defesa", grupo: "Clã", icone: "defesa", modulo: "defesa", tela: () => import("./telas/defesa.js") },
  { id: "cofre", rotulo: "Cofre", curto: "Cofre", grupo: "Clã", icone: "cofre", modulo: "cofre", permissao: ["cofre_ver", "cofre_registrar"], tela: () => import("./telas/cofre.js") },
  { id: "loot", rotulo: "Loot de raid", curto: "Loot", grupo: "Clã", icone: "loot", modulo: "loot", tela: () => import("./telas/loot.js") },

  // ---- gestão ----
  { id: "fila", rotulo: "Liderança", curto: "Liderança", grupo: "Gestão", icone: "fila", permissao: ["aprovacoes_membros", "farm_aprovar_entregas", "relatorios_ver", "cofre_aprovar", "loot_aprovar"], barra: { lideranca: 3 }, badge: "fila", tela: () => import("./telas/fila.js") },
  { id: "aprovar-entregas", rotulo: "Aprovar entregas", curto: "Aprovar", grupo: "Gestão", icone: "aprovar", permissao: ["farm_aprovar_entregas"], badge: "entregas", tela: () => import("./telas/aprovar-entregas.js") },
  { id: "status", rotulo: "Status dos membros", curto: "Status", grupo: "Gestão", icone: "status", permissao: ["relatorios_ver", "membros_gerenciar"], tela: () => import("./telas/status.js") },
  { id: "metas", rotulo: "Metas e recursos", curto: "Metas", grupo: "Gestão", icone: "metas", permissao: ["farm_metas"], tela: () => import("./telas/metas.js") },
  { id: "codigos", rotulo: "Códigos de entrada", curto: "Códigos", grupo: "Gestão", icone: "codigos", permissao: ["codigos_gerar"], tela: () => import("./telas/codigos.js") },
  { id: "patentes", rotulo: "Patentes e permissões", curto: "Patentes", grupo: "Gestão", icone: "patentes", permissao: ["patentes_gerenciar"], tela: () => import("./telas/patentes.js") },
  { id: "upkeep", rotulo: "Upkeep da base", curto: "Upkeep", grupo: "Gestão", icone: "upkeep", modulo: "upkeep", tela: () => import("./telas/upkeep.js") },
  { id: "aliancas", rotulo: "Alianças", curto: "Alianças", grupo: "Gestão", icone: "aliancas", modulo: "aliancas", tela: () => import("./telas/aliancas.js") },
  { id: "alts", rotulo: "Contas alt", curto: "Alts", grupo: "Gestão", icone: "alts", modulo: "alts", permissao: ["membros_gerenciar"], tela: () => import("./telas/alts.js") },
  { id: "sucessao", rotulo: "Sucessão e decisões", curto: "Sucessão", grupo: "Gestão", icone: "sucessao", modulo: "sucessao", tela: () => import("./telas/sucessao.js") },
  { id: "recrutamento", rotulo: "Recrutamento", curto: "Recrutar", grupo: "Gestão", icone: "recrutamento", modulo: "recrutamento", permissao: ["recrutamento_gerenciar"], tela: () => import("./telas/recrutamento.js") },
  { id: "blacklist", rotulo: "Blacklist central", curto: "Blacklist", grupo: "Gestão", icone: "blacklist", permissao: ["blacklist_consultar", "blacklist_registrar"], tela: () => import("./telas/blacklist.js") },
  { id: "config", rotulo: "Configuração do clã", curto: "Config", grupo: "Gestão", icone: "config", permissao: ["config_cla"], tela: () => import("./telas/config.js") },

  // ---- público (sem login) ----
  { id: "recrutar", rotulo: "Vagas abertas", curto: "Vagas", grupo: "Público", icone: "recrutamento", papel: "publico", modulo: "recrutamento", tela: () => import("./telas/recrutar.js") },
];

// Permissões que fazem a barra virar a de liderança.
export const PERMISSOES_LIDERANCA = ["aprovacoes_membros", "farm_aprovar_entregas", "relatorios_ver", "membros_gerenciar", "cofre_aprovar"];

export function moduloLigado(cla, modulo) {
  if (!modulo) return true;
  const m = cla?.config?.modulos;
  return !!(m && m[modulo] === true);
}

/** Pode ver este item? ctx = { cla, papel: 'anon'|'seguidor'|'membro', permissoes: Set } */
export function visivel(item, ctx) {
  if (!item) return false;
  if (!moduloLigado(ctx.cla, item.modulo)) return false;
  if (item.papel === "publico") return true;
  if (item.papel === "seguidor") return ctx.papel === "seguidor";
  if (ctx.papel !== "membro") return false;
  if (item.permissao && !item.permissao.some((p) => ctx.permissoes.has(p))) return false;
  return true;
}

export function ehLideranca(ctx) {
  return PERMISSOES_LIDERANCA.some((p) => ctx.permissoes.has(p));
}

export function itensMenu(ctx) {
  return NAVEGACAO.filter((i) => i.papel !== "publico" && visivel(i, ctx));
}

export function itensBarra(ctx) {
  if (ctx.papel !== "membro") return [];
  const perfil = ehLideranca(ctx) ? "lideranca" : "membro";
  return NAVEGACAO.filter((i) => i.barra?.[perfil] && visivel(i, ctx))
    .sort((a, b) => a.barra[perfil] - b.barra[perfil])
    .slice(0, 4);
}

export function rotaInicial(ctx) {
  if (ctx.papel === "seguidor") return "inicio";
  if (ctx.papel === "membro") return "hoje";
  return "";
}

export function porId(id) { return NAVEGACAO.find((i) => i.id === id); }
