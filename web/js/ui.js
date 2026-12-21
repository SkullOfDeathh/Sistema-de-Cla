// Componentes de interface. REGRA: nada de innerHTML com dado do banco ou do usuário.
// Tudo é montado com createElement + textContent.

/** h('div', {class:'x', onclick: fn}, 'texto', filho, [filhos]) */
export function h(tag, attrs, ...filhos) {
  const el = document.createElement(tag);
  if (attrs) {
    for (const [k, v] of Object.entries(attrs)) {
      if (v === null || v === undefined || v === false) continue;
      if (k === "class") el.className = v;
      else if (k === "dataset") Object.assign(el.dataset, v);
      else if (k.startsWith("on") && typeof v === "function") el.addEventListener(k.slice(2), v);
      else if (k === "text") el.textContent = v;
      else if (k === "value") el.value = v;
      else if (k === "checked" || k === "disabled" || k === "selected" || k === "required" || k === "open" || k === "hidden") el[k] = !!v;
      else el.setAttribute(k, v === true ? "" : String(v));
    }
  }
  anexar(el, filhos);
  return el;
}
function anexar(el, filhos) {
  for (const f of filhos) {
    if (f === null || f === undefined || f === false) continue;
    if (Array.isArray(f)) anexar(el, f);
    else if (f instanceof Node) el.appendChild(f);
    else el.appendChild(document.createTextNode(String(f)));
  }
}
/** append que ignora null/false (o append nativo escreveria "null"). */
export function juntar(el, ...filhos) { anexar(el, filhos); return el; }
export function limpar(el) { while (el.firstChild) el.removeChild(el.firstChild); return el; }

// ---------- ícones (constantes do código, nunca dado externo) ----------
const SVG = "http://www.w3.org/2000/svg";
const ICONES = {
  anexo: ["M12 16V4", "M7.5 8.5 12 4l4.5 4.5", "M4 14v4a2 2 0 0 0 2 2h12a2 2 0 0 0 2-2v-4"],
  inicio: ["M3 11.5 12 4l9 7.5", "M5.5 10v9.5h13V10", "M9.5 19.5v-5h5v5"],
  hoje: ["M7 4h10v5a5 5 0 0 1-10 0z", "M7 5H4a3 3 0 0 0 3 4M17 5h3a3 3 0 0 1-3 4", "M12 14v3M8.5 20h7"],
  registrar: ["M5 4h14a1 1 0 0 1 1 1v14a1 1 0 0 1-1 1H5a1 1 0 0 1-1-1V5a1 1 0 0 1 1-1z", "M12 8.5v7M8.5 12h7"],
  entregas: ["M4 5a1 1 0 0 1 1-1h14a1 1 0 0 1 1 1v3H4z", "M5 8v10a2 2 0 0 0 2 2h10a2 2 0 0 0 2-2V8", "M10 13h4"],
  ficha: ["M4 6a2 2 0 0 1 2-2h12a2 2 0 0 1 2 2v12a2 2 0 0 1-2 2H6a2 2 0 0 1-2-2z", "M9 10.5a2 2 0 1 0 0-.01", "M6.5 16c.6-1.6 1.6-2.4 2.5-2.4s1.9.8 2.5 2.4", "M14 9.5h3.5M14 13h3.5"],
  fichas: ["M9 8.5a3.5 3.5 0 1 0 0-.01", "M3 20c.8-3.2 3-5 6-5s5.2 1.8 6 5", "M16 5.5a3.5 3.5 0 0 1 0 6.5M18.5 15.4c1.4.8 2.3 2.3 2.7 4.6"],
  fila: ["M12 3a9 9 0 1 0 0 18 9 9 0 0 0 0-18z", "M8.5 12.5l2.5 2.5 4.5-5"],
  aprovar: ["M4 12.5l5 5L20 6.5"],
  metas: ["M12 3a9 9 0 1 0 0 18 9 9 0 0 0 0-18z", "M12 7a5 5 0 1 0 0 10 5 5 0 0 0 0-10z", "M12 11.2a.8.8 0 1 0 0 1.6.8.8 0 0 0 0-1.6z"],
  patentes: ["M5 4l7 4 7-4M5 9l7 4 7-4M5 14l7 4 7-4"],
  codigos: ["M7 14a4 4 0 1 1 3.9-5H21v3h-2v3h-3v-3h-5.1A4 4 0 0 1 7 14z", "M7 11.5a1 1 0 1 0 0-.01"],
  status: ["M3 12h4l3-7 4 14 3-7h4"],
  config: ["M12 9a3 3 0 1 0 0 6 3 3 0 0 0 0-6z", "M19.4 15a1.7 1.7 0 0 0 .3 1.8l.1.1a2 2 0 1 1-2.8 2.8l-.1-.1a1.7 1.7 0 0 0-1.8-.3 1.7 1.7 0 0 0-1 1.5V21a2 2 0 1 1-4 0v-.1a1.7 1.7 0 0 0-1.1-1.5 1.7 1.7 0 0 0-1.8.3l-.1.1a2 2 0 1 1-2.8-2.8l.1-.1a1.7 1.7 0 0 0 .3-1.8 1.7 1.7 0 0 0-1.5-1H3a2 2 0 1 1 0-4h.1a1.7 1.7 0 0 0 1.5-1.1 1.7 1.7 0 0 0-.3-1.8l-.1-.1a2 2 0 1 1 2.8-2.8l.1.1a1.7 1.7 0 0 0 1.8.3H9a1.7 1.7 0 0 0 1-1.5V3a2 2 0 1 1 4 0v.1a1.7 1.7 0 0 0 1 1.5 1.7 1.7 0 0 0 1.8-.3l.1-.1a2 2 0 1 1 2.8 2.8l-.1.1a1.7 1.7 0 0 0-.3 1.8V9a1.7 1.7 0 0 0 1.5 1H21a2 2 0 1 1 0 4h-.1a1.7 1.7 0 0 0-1.5 1z"],
  mais: ["M4 7h16M4 12h16M4 17h16"],
  fechar: ["M6 6l12 12M18 6L6 18"],
  copiar: ["M9 9h10v11H9z", "M5 15V4h11"],
  sair: ["M15 4h3a2 2 0 0 1 2 2v12a2 2 0 0 1-2 2h-3", "M10 17l-5-5 5-5M5 12h11"],
  conta: ["M12 4a4 4 0 1 0 0 8 4 4 0 0 0 0-8z", "M4 21c1-4 4-6 8-6s7 2 8 6"],
  cofre: ["M4 5h16v14H4z", "M12 9a3 3 0 1 0 0 6 3 3 0 0 0 0-6z", "M12 12h3M7 19v2M17 19v2"],
  loot: ["M4 10h16v10H4z", "M3 6h18v4H3z", "M12 6v14"],
  calendario: ["M4 6h16v14H4z", "M4 10h16M9 3v5M15 3v5"],
  wipe: ["M4 12a8 8 0 0 1 14-5.3M20 12a8 8 0 0 1-14 5.3", "M18 3v4h-4M6 21v-4h4"],
  defesa: ["M12 3l7 3v5c0 4.5-3 8-7 10-4-2-7-5.5-7-10V6z"],
  battle: ["M5 19l14-14M15 5h4v4M9 19H5v-4", "M5 5l5 5M14 14l5 5"],
  aliancas: ["M8 12l3 3 5-6", "M3 12l4-4 3 2 4-3 3 2 4 3-6 6-3-1-2 2z"],
  upkeep: ["M4 20V9l8-5 8 5v11z", "M9 20v-6h6v6"],
  sucessao: ["M4 17l-1-8 5 4 4-6 4 6 5-4-1 8z", "M4.5 20.5h15"],
  alts: ["M8 8a3 3 0 1 0 0-.01M16 14a3 3 0 1 0 0-.01", "M10.5 10.5l3 2"],
  recrutamento: ["M9 8.5a3.5 3.5 0 1 0 0-.01", "M3 20c.8-3.2 3-5 6-5s5.2 1.8 6 5", "M19 8v6M16 11h6"],
  blacklist: ["M12 3a9 9 0 1 0 0 18 9 9 0 0 0 0-18z", "M5.6 5.6l12.8 12.8"],
  ausencia: ["M12 3a9 9 0 1 0 0 18 9 9 0 0 0 0-18z", "M12 7v5l3 3"],
  camera: ["M4 8h3l2-3h6l2 3h3v11H4z", "M12 10a3.5 3.5 0 1 0 0 7 3.5 3.5 0 0 0 0-7z"],
};
export function icone(nome) {
  const svg = document.createElementNS(SVG, "svg");
  svg.setAttribute("viewBox", "0 0 24 24");
  svg.setAttribute("fill", "none");
  svg.setAttribute("stroke", "currentColor");
  svg.setAttribute("stroke-width", "1.9");
  svg.setAttribute("stroke-linecap", "round");
  svg.setAttribute("stroke-linejoin", "round");
  svg.setAttribute("aria-hidden", "true");
  svg.setAttribute("focusable", "false");
  for (const d of ICONES[nome] || ICONES.inicio) {
    const p = document.createElementNS(SVG, "path");
    p.setAttribute("d", d);
    svg.appendChild(p);
  }
  return svg;
}
export function iconeGoogle() {
  const svg = document.createElementNS(SVG, "svg");
  svg.setAttribute("viewBox", "0 0 48 48");
  svg.setAttribute("aria-hidden", "true");
  const partes = [
    ["#FFC107", "M43.6 20.5H42V20H24v8h11.3C33.7 32.7 29.2 36 24 36c-6.6 0-12-5.4-12-12s5.4-12 12-12c3.1 0 5.8 1.2 7.9 3.1l5.7-5.7C34 6.1 29.3 4 24 4 12.9 4 4 12.9 4 24s8.9 20 20 20 20-8.9 20-20c0-1.3-.1-2.4-.4-3.5z"],
    ["#FF3D00", "M6.3 14.7l6.6 4.8C14.7 15.1 19 12 24 12c3.1 0 5.8 1.2 7.9 3.1l5.7-5.7C34 6.1 29.3 4 24 4 16.3 4 9.7 8.3 6.3 14.7z"],
    ["#4CAF50", "M24 44c5.2 0 9.9-2 13.4-5.2l-6.2-5.2C29.2 35.1 26.7 36 24 36c-5.2 0-9.6-3.3-11.3-7.9l-6.5 5C9.5 39.6 16.2 44 24 44z"],
    ["#1976D2", "M43.6 20.5H42V20H24v8h11.3c-.8 2.2-2.2 4.2-4.1 5.6l6.2 5.2C37 39.2 44 34 44 24c0-1.3-.1-2.4-.4-3.5z"],
  ];
  for (const [cor, d] of partes) {
    const p = document.createElementNS(SVG, "path");
    p.setAttribute("fill", cor);
    p.setAttribute("d", d);
    svg.appendChild(p);
  }
  return svg;
}

// ---------- avisos ----------
export function avisar(texto, tipo = "ok", ms = 4200) {
  const caixa = document.getElementById("avisos");
  if (!caixa) return;
  const a = h("div", { class: `aviso aviso-${tipo}`, role: tipo === "erro" ? "alert" : "status" }, texto);
  caixa.appendChild(a);
  setTimeout(() => a.remove(), ms);
}

// ---------- estados de tela ----------
export function carregando(texto = "Carregando…") {
  return h("div", { class: "carregando", role: "status" }, h("span", { class: "girando", "aria-hidden": "true" }), h("span", null, texto));
}
export function esqueleto(n = 3) {
  return h("div", { "aria-hidden": "true" }, Array.from({ length: n }, () => h("div", { class: "esqueleto" })));
}
export function vazio(titulo, texto, acao, nomeIcone = "entregas") {
  return h("div", { class: "estado" }, h("span", { class: "estado-icone" }, icone(nomeIcone)), h("strong", null, titulo), texto ? h("p", null, texto) : null, acao || null);
}

/** Avatar com as iniciais do nick, recortado como a carta do Lobo. Decorativo: o nick já aparece ao lado. */
export function avatar(nick, extra = "") {
  const limpo = String(nick || "?").replace(/[^\p{L}\p{N} _-]/gu, "").trim();
  const partes = limpo.split(/[\s_-]+/).filter(Boolean);
  const ini = (partes.length > 1 ? partes[0][0] + partes[1][0] : limpo.slice(0, 2)) || "?";
  let n = 0; for (const c of limpo) n = (n * 31 + c.codePointAt(0)) % 40;
  const el = h("span", { class: `avatar ${extra}`.trim(), "aria-hidden": "true" }, ini.toUpperCase());
  el.style.setProperty("--tom", String(200 + n)); // via CSSOM: a CSP bloqueia atributo style
  return el;
}

/** Envolve um <input type=file> num alvo grande e em português. O input continua sendo o campo real. */
export function seletorArquivo(input, texto = "Escolher imagem", dica = "PNG ou JPG") {
  input.classList.add("arquivo-input");
  const nome = h("span", { class: "arquivo-nome" }, dica);
  const rotulo = h("span", { class: "arquivo-texto" }, texto);
  input.addEventListener("change", () => {
    const fs = [...(input.files || [])];
    nome.textContent = fs.length ? (fs.length === 1 ? fs[0].name : `${fs.length} arquivos escolhidos`) : dica;
    rotulo.textContent = fs.length ? "Trocar arquivo" : texto;
    alvo.classList.toggle("tem-arquivo", fs.length > 0);
  });
  const alvo = h("span", { class: "arquivo" }, input, h("span", { class: "arquivo-icone" }, icone("anexo")), h("span", { class: "arquivo-info" }, rotulo, nome));
  return alvo;
}
export function erroBloco(msg, tentarDeNovo) {
  return h("div", { class: "estado estado-erro", role: "alert" },
    h("strong", null, "Não deu para carregar"),
    h("p", null, msg),
    tentarDeNovo ? h("button", { type: "button", class: "botao botao-fantasma botao-pequeno", onclick: tentarDeNovo }, "Tentar de novo") : null);
}

/** Monta uma tela com cabeçalho e uma área que alterna carregando/erro/conteúdo. */
export function tela(titulo, sub) {
  const corpo = h("div", { class: "tela-corpo" });
  const raiz = h("section", { class: "tela", "aria-labelledby": "titulo-h1" },
    h("header", { class: "tela-cabeca" }, h("h1", { id: "titulo-h1" }, titulo), sub ? h("p", null, sub) : null),
    corpo);
  return { raiz, corpo };
}

/** Executa carregar() mostrando estados. Retorna o resultado ou null em erro. */
export async function comEstados(area, carregar, montar) {
  area.classList.add("pilha");
  limpar(area).appendChild(esqueleto(3));
  try {
    const dados = await carregar();
    limpar(area);
    area.classList.add("tela-nova");
    montar(dados);
    setTimeout(() => area.classList.remove("tela-nova"), 900);
  } catch (e) {
    limpar(area).appendChild(erroBloco(mensagemErro(e), () => comEstados(area, carregar, montar)));
  }
}

// ---------- campos ----------
let seq = 0;
export function campo(rotulo, input, ajuda) {
  const id = input.id || `c${++seq}`;
  input.id = id;
  const ajudaEl = ajuda ? h("p", { class: "ajuda", id: `${id}-ajuda` }, ajuda) : null;
  if (ajudaEl) input.setAttribute("aria-describedby", `${id}-ajuda`);
  const erro = h("p", { class: "erro-campo", id: `${id}-erro`, hidden: true });
  const controle = input.type === "file" ? seletorArquivo(input, input.multiple ? "Escolher arquivos" : "Escolher imagem", input.multiple ? "Imagens ou vídeos" : "PNG ou JPG") : input;
  return h("div", { class: "campo" }, h("label", { for: id }, rotulo), controle, ajudaEl, erro);
}
export function marcarErro(input, msg) {
  const caixa = document.getElementById(`${input.id}-erro`);
  if (msg) {
    input.setAttribute("aria-invalid", "true");
    if (caixa) { caixa.textContent = msg; caixa.hidden = false; input.setAttribute("aria-errormessage", caixa.id); }
  } else {
    input.removeAttribute("aria-invalid");
    if (caixa) { caixa.textContent = ""; caixa.hidden = true; }
  }
}
export function selecao(opcoes, valor, attrs = {}) {
  return h("select", attrs, opcoes.map(([v, t]) => h("option", { value: v, selected: String(v) === String(valor) }, t)));
}

/** Botão que mostra "…" e trava enquanto a ação roda. */
export async function ocupado(botao, fn, textoOcupado = "Salvando…") {
  if (botao.dataset.ocupado) return;
  const original = Array.from(botao.childNodes);
  botao.dataset.ocupado = "1";
  botao.disabled = true;
  limpar(botao).append(h("span", { class: "girando", "aria-hidden": "true" }), textoOcupado);
  try { return await fn(); }
  finally {
    delete botao.dataset.ocupado;
    botao.disabled = false;
    limpar(botao).append(...original);
  }
}

// ---------- confirmar ----------
export function confirmar({ titulo, texto, sim = "Confirmar", perigo = false, extra = null }) {
  const dlg = document.getElementById("folha-confirmar");
  document.getElementById("confirmar-titulo").textContent = titulo;
  document.getElementById("confirmar-texto").textContent = texto || "";
  const ex = limpar(document.getElementById("confirmar-extra"));
  if (extra) ex.appendChild(extra);
  const bSim = document.getElementById("confirmar-sim");
  bSim.textContent = sim;
  bSim.classList.toggle("botao-ok", !perigo && sim.startsWith("Aprovar"));
  return new Promise((resolver) => {
    dlg.addEventListener("close", () => resolver(dlg.returnValue === "sim"), { once: true });
    dlg.returnValue = "";
    dlg.showModal();
  });
}
/** Pede um texto (motivo). Retorna string ou null. */
export async function pedirTexto({ titulo, texto, rotulo, sim, obrigatorio = true }) {
  const input = h("textarea", { name: "motivo", rows: "3", autocomplete: "off", maxlength: "300" });
  const ok = await confirmar({ titulo, texto, sim, extra: campo(rotulo, input) });
  if (!ok) return null;
  const v = input.value.trim();
  if (obrigatorio && !v) { avisar("Escreve o motivo para continuar.", "erro"); return null; }
  return v;
}

// ---------- copiar ----------
export async function copiar(texto, rotulo = "Copiado.") {
  try {
    await navigator.clipboard.writeText(texto);
    avisar(rotulo);
    return true;
  } catch {
    const ta = h("textarea", { class: "so-leitor", "aria-hidden": "true" });
    ta.value = texto;
    document.body.appendChild(ta);
    ta.select();
    let ok = false;
    try { ok = document.execCommand("copy"); } catch { ok = false; }
    ta.remove();
    avisar(ok ? rotulo : "Não deu para copiar. Seleciona o texto e copia na mão.", ok ? "ok" : "erro");
    return ok;
  }
}
export function botaoCopiar(texto, rotulo = "Copiar", aviso = "Copiado.") {
  return h("button", { type: "button", class: "botao botao-fantasma botao-pequeno", onclick: () => copiar(typeof texto === "function" ? texto() : texto, aviso) }, icone("copiar"), rotulo);
}

// ---------- formatação ----------
const fmtNum = new Intl.NumberFormat("pt-BR");
const fmtData = new Intl.DateTimeFormat("pt-BR", { day: "2-digit", month: "2-digit" });
const fmtDataLonga = new Intl.DateTimeFormat("pt-BR", { day: "2-digit", month: "2-digit", year: "numeric" });
const fmtDataHora = new Intl.DateTimeFormat("pt-BR", { day: "2-digit", month: "2-digit", hour: "2-digit", minute: "2-digit" });
export const num = (n) => fmtNum.format(Number(n) || 0);
function paraData(v) {
  if (!v) return null;
  if (v instanceof Date) return v;
  // "2026-12-21" (date puro) → meio-dia local para não pular de dia por fuso
  if (/^\d{4}-\d{2}-\d{2}$/.test(v)) return new Date(`${v}T12:00:00`);
  const d = new Date(v);
  return isNaN(d) ? null : d;
}
export const data = (v) => { const d = paraData(v); return d ? fmtData.format(d) : "—"; };
export const dataLonga = (v) => { const d = paraData(v); return d ? fmtDataLonga.format(d) : "—"; };
export const dataHora = (v) => { const d = paraData(v); return d ? fmtDataHora.format(d) : "—"; };
export function hojeISO() {
  const d = new Date();
  return `${d.getFullYear()}-${String(d.getMonth() + 1).padStart(2, "0")}-${String(d.getDate()).padStart(2, "0")}`;
}
export function relativo(v) {
  const d = paraData(v);
  if (!d) return "—";
  const s = Math.round((Date.now() - d.getTime()) / 1000);
  if (s < 60) return "agora";
  if (s < 3600) return `há ${Math.floor(s / 60)} min`;
  if (s < 86400) return `há ${Math.floor(s / 3600)} h`;
  return `há ${Math.floor(s / 86400)} d`;
}

export const STATUS_FICHA = { em_teste: "Em teste", aguardando: "Aguardando", ativo: "Ativo", saiu: "Saiu" };
export const STATUS_ATIVIDADE = { ativo: "Ativo", risco: "Em risco", inativo: "Inativo", ausente: "Ausência avisada" };
export function seloStatus(status, mapa = STATUS_FICHA) {
  const classe = { ativo: "selo-ok", em_teste: "selo-alerta", aguardando: "selo-alerta", risco: "selo-alerta", saiu: "selo-perigo", inativo: "selo-perigo", aprovado: "selo-ok", pendente: "selo-alerta", recusado: "selo-perigo", anulado: "selo-neutro", ausente: "selo-neutro" }[status] || "selo-neutro";
  const rotulos = { ...mapa, aprovado: "Aprovada", pendente: "Pendente", recusado: "Recusada", anulado: "Anulada" };
  return h("span", { class: `selo ${classe}` }, rotulos[status] || status || "—");
}

// ---------- erros ----------
// Códigos de erro das edge functions (docs/PLANO.md → Contratos da central)
const CODIGOS = {
  login_necessario: "Sua sessão caiu. Entra de novo.",
  sem_permissao: "Sua patente não tem permissão para isso.",
  pedido_invalido: "Pedido inválido. Recarrega a fila.",
  json_invalido: "Pedido inválido. Recarrega a página.",
  pedido_nao_encontrado: "Pedido não encontrado. Recarrega a fila.",
  pedido_nao_esta_aberto: "Esse pedido já foi decidido. Recarrega a fila.",
  central_nao_configurada: "A central ainda não está ligada neste clã. Avisa o dono do sistema.",
  erro_ao_gravar: "Validou, mas não deu para gravar. Tenta de novo.",
  rota_inexistente: "Função não encontrada. Avisa o dono do sistema.",
  ocorrencia_nao_encontrada: "Ocorrência não encontrada ou já encerrada.",
  id_oxide_invalido: "ID inválido: só números, 4 a 20 dígitos.",
  nick_invalido: "Nick inválido.",
  tipo_invalido: "Escolhe o tipo da ocorrência.",
  descricao_invalida: "A descrição precisa de 10 a 2000 caracteres.",
  provas_obrigatorias: "Manda pelo menos 1 prova (print ou vídeo).",
  prova_invalida: "Uma das provas é inválida. Manda de novo.",
  texto_invalido: "A resposta precisa de 10 a 2000 caracteres.",
  extensao_invalida: "Formato não aceito. Usa PNG, JPG, WEBP, MP4, WEBM ou MOV.",
  ja_registrada: "Seu clã já tem uma ocorrência ativa desse ID.",
  limite_semanal: "Seu clã chegou no limite de registros da semana.",
  respostas_pendentes_demais: "Essa ocorrência já tem respostas demais esperando moderação.",
  cla_punido: "Seu clã está bloqueado na blacklist por denúncia falsa comprovada.",
  central_indisponivel: "A central não respondeu. Tenta de novo em alguns minutos.",
  central_recusou_credencial: "A central recusou a credencial do clã. Avisa o dono do sistema.",
};

const TRADUCOES = [
  [/sem permiss/i, "Sua patente não tem permissão para isso."],
  [/c[óo]digo inv[áa]lido|usado ou vencido/i, "Código inválido, já usado ou vencido. Pede um novo para a liderança."],
  [/j[áa] existe pedido aberto/i, "Você já tem um pedido aberto. Espera a liderança decidir."],
  [/n[ãa]o validado/i, "O ID ainda não foi validado no Oxide. Toca em Validar no Oxide primeiro."],
  [/Failed to fetch|NetworkError|network/i, "Sem conexão. Confere a internet e tenta de novo."],
  [/JWT|session|not authenticated|login necess/i, "Sua sessão caiu. Entra de novo."],
  [/Invalid login credentials/i, "E-mail ou senha errados."],
  [/Email not confirmed/i, "Confirma o e-mail pelo link que mandamos antes de entrar."],
  [/User already registered/i, "Esse e-mail já tem conta. Usa Entrar."],
  [/Password should be at least/i, "A senha precisa de pelo menos 6 caracteres."],
  [/could not find the function|function .* does not exist|PGRST202|42883/i, "Essa função ainda não está ligada no servidor do clã."],
  [/schema cache|PGRST205|42P01|relation .* does not exist/i, "O servidor do clã ainda não foi preparado. Avisa o dono do sistema."],
];
export function mensagemErro(e) {
  const bruto = (e && (e.message || e.error_description || e.msg)) || String(e || "Erro desconhecido");
  if (CODIGOS[bruto.trim()]) return CODIGOS[bruto.trim()];
  for (const [re, txt] of TRADUCOES) if (re.test(bruto)) return txt;
  return bruto.length > 160 ? `${bruto.slice(0, 157)}…` : bruto;
}
export function falhou(e) { avisar(mensagemErro(e), "erro", 6000); }
