// Boot do app: site → clã (tema) → sessão → perfil → permissões → rota.
import { resolverSite } from "../config.js";
import * as api from "./api.js";
import { h, limpar, icone, avisar, erroBloco, carregando, confirmar, mensagemErro } from "./ui.js";
import { NAVEGACAO, visivel, itensMenu, itensBarra, rotaInicial, porId } from "./navegacao.js";
import { aplicarTema } from "./tema.js";

const main = document.getElementById("conteudo");
const barra = document.getElementById("barra");
const topo = document.getElementById("topo");
const folhaMais = document.getElementById("folha-mais");

const ctx = {
  site: null,
  cla: null,
  sessao: null,
  user: null,
  perfil: null,
  membro: null,
  papel: "anon",            // anon | seguidor | membro
  permissoes: new Set(),
  contadores: {},
  sujo: false,              // tela com formulário preenchido (guarda de navegação)
  pode(...chaves) { return chaves.some((c) => this.permissoes.has(c)); },
  ir(rota) { if (location.hash === `#${rota}`) rotear(); else location.hash = rota; },
  titulo(t) { document.getElementById("titulo-tela").textContent = t || ""; },
  async recarregar() { await carregarContexto(); montarCromo(); rotear(); },
  atualizarContadores: () => atualizarContadores(),
};

let rotaAtual = null;
let ignorarProximoHash = false;

// ---------------- boot ----------------
async function boot() {
  ctx.site = resolverSite();
  if (!ctx.site) {
    mostrarFatal("Este endereço não está ligado a nenhum clã.", "Confere o link que a liderança mandou.");
    return;
  }
  try {
    await api.iniciar(ctx.site);
  } catch (e) {
    mostrarFatal("Não deu para abrir o sistema.", mensagemErro(e), true);
    return;
  }
  try {
    const cla = await api.ler("clas", { select: "id, slug, nome, tag, tema, config", filtros: [["slug", "eq", ctx.site.slug]], um: true });
    if (!cla) { mostrarFatal("Clã não encontrado.", "Esse site ainda não foi configurado. Avisa o dono do sistema."); return; }
    ctx.cla = cla;
    aplicarTema(cla, ctx.site.slug);
  } catch (e) {
    aplicarTema(null, ctx.site.slug);
    mostrarFatal("Não deu para carregar o clã.", mensagemErro(e), true);
    return;
  }

  api.aoMudarSessao(async (evento, s) => {
    if (evento === "SIGNED_OUT") { location.hash = ""; location.reload(); return; }
    if (evento === "SIGNED_IN" && !ctx.sessao && s) { ctx.sessao = s; await entrar(); }
    if (evento === "TOKEN_REFRESHED" && s) ctx.sessao = s;
  });

  window.addEventListener("hashchange", aoMudarHash);
  window.addEventListener("beforeunload", (ev) => { if (ctx.sujo) { ev.preventDefault(); ev.returnValue = ""; } });
  document.getElementById("btn-conta").addEventListener("click", abrirMenu);
  folhaMais.querySelector("[data-fechar]").append(icone("fechar"));
  folhaMais.querySelector("[data-fechar]").addEventListener("click", () => folhaMais.close());
  folhaMais.addEventListener("click", (ev) => { if (ev.target === folhaMais) folhaMais.close(); });

  // Página pública não precisa de login.
  const rota = rotaDoHash().id;
  if (rota && porId(rota)?.papel === "publico") {
    ctx.papel = "anon";
    montarCromo();
    rotear();
    return;
  }

  try {
    ctx.sessao = await api.sessao();
  } catch (e) {
    mostrarFatal("Não deu para checar seu login.", mensagemErro(e), true);
    return;
  }
  if (ctx.sessao) await entrar();
  else await mostrarLogin();
  registrarSW();
}

async function entrar() {
  limpar(main).appendChild(carregando("Abrindo o clã…"));
  try {
    await carregarContexto();
  } catch (e) {
    limpar(main).appendChild(erroBloco(mensagemErro(e), () => entrar()));
    return;
  }
  if (ctx.perfil && ctx.perfil.cla_id !== ctx.cla.id) {
    mostrarOutroCla();
    return;
  }
  if (ctx.perfil && !ctx.perfil.completo_em) {
    topo.hidden = true;
    barra.hidden = true;
    const mod = await import("./telas/completar.js");
    limpar(main);
    mod.render(main, ctx, () => entrar());
    return;
  }
  montarCromo();
  if (!rotaDoHash().id) { ignorarProximoHash = true; location.replace(`#${rotaInicial(ctx)}`); }
  rotear();
  atualizarContadores();
}

async function carregarContexto() {
  ctx.sessao = ctx.sessao || await api.sessao();
  ctx.user = ctx.sessao?.user || null;
  if (!ctx.user) { ctx.papel = "anon"; return; }
  // Regra 1: seguidor só consulta o próprio perfil.
  let perfil = await api.ler("perfis", { select: "user_id, cla_id, display_name, papel, nick_jogo, contato, completo_em", filtros: [["user_id", "eq", ctx.user.id]], um: true });
  if (!perfil) {
    const md = ctx.user.user_metadata || {};
    const nome = (md.nome || md.full_name || md.name || (ctx.user.email || "").split("@")[0] || "").slice(0, 40);
    await api.rpc("entrar_no_cla", { p_slug: ctx.cla.slug, p_nome: nome });
    perfil = await api.ler("perfis", { select: "user_id, cla_id, display_name, papel, nick_jogo, contato, completo_em", filtros: [["user_id", "eq", ctx.user.id]], um: true });
  }
  ctx.perfil = perfil;
  if (!perfil || perfil.cla_id !== ctx.cla.id) { ctx.papel = "anon"; return; }
  if (perfil.papel !== "membro") {
    ctx.papel = "seguidor";
    ctx.permissoes = new Set();
    ctx.membro = null;
    return;
  }
  const [perms, membro] = await Promise.all([
    api.rpc("minhas_permissoes"),
    // RLS de membros deixa ler a própria linha.
    api.ler("membros", { select: "id, id_oxide, nick, patente_id, status, grupo, entrou_em, lider_supremo, alt_de", filtros: [["user_id", "eq", ctx.user.id]], um: true }),
  ]);
  ctx.permissoes = new Set(perms || []);
  ctx.membro = membro;
  // Ficha "saiu" ou sem ficha ativa: o banco trata como sem acesso de membro.
  ctx.papel = membro && membro.status !== "saiu" ? "membro" : "seguidor";
}

// O nome da tela só aparece no topo quando o título grande sai da vista (evita repetir o h1).
let obsTitulo = null;
function observarTitulo() {
  obsTitulo?.disconnect();
  const h1 = main.querySelector(".tela-cabeca h1");
  topo.classList.toggle("mostra-titulo", !h1);
  if (!h1 || !("IntersectionObserver" in window)) return;
  obsTitulo = new IntersectionObserver(([e]) => topo.classList.toggle("mostra-titulo", !e.isIntersecting), { rootMargin: "-64px 0px 0px 0px" });
  obsTitulo.observe(h1);
}

// ---------------- cromo (topo, barra, menu) ----------------
function montarCromo() {
  topo.hidden = false;
  document.getElementById("btn-conta").hidden = ctx.papel === "anon";
  const bConta = document.getElementById("btn-conta");
  if (!bConta.firstChild) bConta.append(icone(ctx.papel === "membro" ? "mais" : "conta"));
  document.getElementById("marca").setAttribute("href", ctx.papel === "anon" ? "#" : `#${rotaInicial(ctx)}`);
  montarBarra();
}

function montarBarra() {
  limpar(barra);
  const itens = itensBarra(ctx);
  if (!itens.length) { barra.hidden = true; document.body.classList.remove("com-barra"); return; }
  for (const item of itens) {
    const a = h("a", { href: `#${item.id}`, dataset: { rota: item.id } }, icone(item.icone), h("span", null, item.curto));
    if (item.badge) a.appendChild(h("span", { class: "contador", dataset: { badge: item.badge }, hidden: true }));
    barra.appendChild(a);
  }
  const mais = h("button", { type: "button", "aria-haspopup": "dialog", onclick: abrirMenu }, icone("mais"), h("span", null, "Mais"),
    h("span", { class: "contador", dataset: { badge: "mais" }, hidden: true }));
  barra.appendChild(mais);
  barra.hidden = false;
  document.body.classList.add("com-barra");
  // Na barra, "Mais" substitui o botão do topo.
  document.getElementById("btn-conta").hidden = true;
  marcarAtivo();
}

function abrirMenu() {
  const corpo = limpar(document.getElementById("folha-mais-corpo"));
  const itens = itensMenu(ctx);
  let grupo = "";
  const nav = h("nav", { "aria-label": "Todas as telas" });
  for (const item of itens) {
    if (item.grupo !== grupo) { grupo = item.grupo; nav.appendChild(h("p", { class: "menu-grupo" }, grupo)); }
    const n = item.badge ? ctx.contadores[item.badge] || 0 : 0;
    nav.appendChild(h("a", { class: "menu-item", href: `#${item.id}`, "aria-current": rotaAtual === item.id ? "page" : null, onclick: () => folhaMais.close() },
      icone(item.icone), h("span", null, item.rotulo), n ? h("span", { class: "contador-menu", "aria-label": `${n} pendentes` }, String(n)) : null));
  }
  corpo.appendChild(nav);
  const quem = ctx.membro?.nick || ctx.perfil?.display_name || ctx.user?.email || "";
  corpo.appendChild(h("div", { class: "bloco" },
    h("p", { class: "fraco pequeno" }, "Conectado como"),
    h("p", { class: "quebra" }, h("strong", null, quem)),
    h("button", { type: "button", class: "botao botao-fantasma botao-cheio", onclick: sairDaConta }, icone("sair"), "Sair da conta")));
  folhaMais.showModal();
}

async function sairDaConta() {
  if (ctx.sujo && !(await confirmar({ titulo: "Sair sem salvar?", texto: "O que você digitou nesta tela vai se perder.", sim: "Sair", perigo: true }))) return;
  ctx.sujo = false;
  folhaMais.close();
  await api.sair();
  location.hash = "";
  location.reload();
}

function marcarAtivo() {
  for (const a of barra.querySelectorAll("a[data-rota]")) {
    if (a.dataset.rota === rotaAtual) a.setAttribute("aria-current", "page");
    else a.removeAttribute("aria-current");
  }
}

async function atualizarContadores() {
  if (ctx.papel !== "membro") return;
  const c = {};
  try {
    if (ctx.pode("aprovacoes_membros", "farm_aprovar_entregas", "relatorios_ver", "cofre_aprovar", "loot_aprovar")) {
      const { carregarFila } = await import("./telas/fila.js");
      const fila = await carregarFila().catch(() => []);
      let total = fila.length;
      if (!fila.completa && ctx.pode("aprovacoes_membros")) {
        const pedidos = await api.ler("pedidos_promocao_lideranca", { select: "id", filtros: [["status", "eq", "aberto"]] }).catch(() => []);
        total += pedidos.length;
      }
      c.fila = total;
      const outros = fila;
      c.entregas = outros.filter((f) => (f.tipo || f.area) === "entrega").length;
    }
  } catch { /* contador é enfeite: falha não trava a tela */ }
  ctx.contadores = c;
  const visiveisNaBarra = new Set(Array.from(barra.querySelectorAll("[data-badge]")).map((b) => b.dataset.badge));
  let resto = 0;
  for (const [k, n] of Object.entries(c)) if (!visiveisNaBarra.has(k) && k !== "entregas") resto += n || 0;
  for (const b of barra.querySelectorAll("[data-badge]")) {
    const n = b.dataset.badge === "mais" ? resto : c[b.dataset.badge] || 0;
    b.textContent = n > 99 ? "99+" : String(n);
    b.hidden = !n;
    b.setAttribute("aria-label", `${n} pendentes`);
  }
}

// ---------------- rotas ----------------
function rotaDoHash() {
  const bruto = decodeURIComponent(location.hash.replace(/^#\/?/, ""));
  const [id, ...resto] = bruto.split("/");
  return { id: id || "", param: resto.join("/") || null };
}

async function aoMudarHash() {
  if (ignorarProximoHash) { ignorarProximoHash = false; return; }
  if (ctx.sujo && rotaAtual) {
    const destino = location.hash;
    ignorarProximoHash = true;
    history.back();
    const ok = await confirmar({ titulo: "Sair sem salvar?", texto: "O que você digitou nesta tela vai se perder.", sim: "Sair sem salvar", perigo: true });
    if (!ok) return;
    ctx.sujo = false;
    location.hash = destino;
    return;
  }
  rotear();
}

let geracao = 0;
async function rotear() {
  const { id, param } = rotaDoHash();
  let item = porId(id);
  if (!item || !visivel(item, ctx) || (ctx.papel === "anon" && item.papel !== "publico")) {
    if (ctx.papel === "anon" && !(item && item.papel === "publico" && visivel(item, ctx))) {
      if (item?.papel === "publico") { mostrarFatal("Página fechada.", "Este clã não está recrutando pelo site agora."); return; }
      await mostrarLogin();
      return;
    }
    if (id && item) avisar("Sua patente não abre essa tela.", "erro");
    else if (id) avisar("Essa tela não existe.", "erro");
    ignorarProximoHash = true;
    location.replace(`#${rotaInicial(ctx)}`);
    item = porId(rotaInicial(ctx));
  }
  rotaAtual = item.id;
  ctx.sujo = false;
  ctx.titulo(item.id === rotaInicial(ctx) ? "" : item.curto);
  document.title = `${item.rotulo} · ${ctx.cla?.nome || "Clã"}`;
  marcarAtivo();
  const minha = ++geracao;
  limpar(main).appendChild(carregando());
  try {
    const mod = await item.tela();
    if (minha !== geracao) return;
    limpar(main);
    await mod.render(main, ctx, param);
  } catch (e) {
    if (minha !== geracao) return;
    console.warn("tela", item.id, e);
    limpar(main).appendChild(erroBloco(mensagemErro(e), () => rotear()));
  }
  if (minha === geracao) {
    observarTitulo();
    // Linhas entram em cascata só na chegada da tela; filtrar e buscar depois não repete a animação.
    const t = main.querySelector(".tela");
    if (t) { t.classList.add("tela-nova"); setTimeout(() => t.classList.remove("tela-nova"), 900); }
    window.scrollTo(0, 0);
    main.focus({ preventScroll: true });
  }
}

async function mostrarLogin() {
  topo.hidden = true;
  barra.hidden = true;
  document.body.classList.remove("com-barra");
  const mod = await import("./telas/login.js");
  limpar(main);
  mod.render(main, ctx);
}

function mostrarOutroCla() {
  topo.hidden = false;
  limpar(main).appendChild(h("section", { class: "tela" },
    h("h1", null, "Essa conta é de outro clã"),
    h("p", { class: "fraco" }, "Cada conta entra em um clã só. Sai e entra com outro e-mail para usar este site."),
    h("button", { type: "button", class: "botao botao-cheio", onclick: async () => { await api.sair(); location.reload(); } }, "Sair da conta")));
}

function mostrarFatal(titulo, texto, tentar = false) {
  limpar(main).appendChild(h("section", { class: "tela" },
    h("h1", null, titulo),
    h("p", { class: "fraco" }, texto),
    tentar ? h("button", { type: "button", class: "botao", onclick: () => location.reload() }, "Recarregar") : null));
}

// ---------------- PWA ----------------
function registrarSW() {
  if (!("serviceWorker" in navigator) || api.ehDemo()) return;
  navigator.serviceWorker.register("sw.js").catch(() => {});
  let recarregou = false;
  navigator.serviceWorker.addEventListener("controllerchange", () => {
    // Versão nova entra sozinha — mas nunca no meio de um formulário preenchido.
    if (recarregou) return;
    const aplicar = () => { if (!ctx.sujo) { recarregou = true; location.reload(); } else setTimeout(aplicar, 5000); };
    aplicar();
  });
}

boot();
