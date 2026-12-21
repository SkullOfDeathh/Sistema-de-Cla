// Hoje: o que falta (minha_situacao) em destaque + ranking (ranking). Só aparência mudou na v2;
// as chamadas ao banco são as mesmas (mais a leitura de membros_publico para patente e ID no ranking).
import * as api from "../api.js";
import { h, tela, comEstados, vazio, num, limpar, hojeISO } from "../ui.js";
import { iconeRecurso } from "./_comum.js";

const ROTULO_PERIODO = { dia: "hoje", semana: "nesta semana", semanal: "nesta semana", diaria: "hoje" };
const SVG = "http://www.w3.org/2000/svg";

export async function render(main, ctx) {
  const { raiz, corpo } = tela("Hoje");
  raiz.classList.add("tela-hoje");
  main.appendChild(raiz);
  const heroi = h("div");
  const resumo = h("div", { class: "resumo-dupla", hidden: true });
  const areaRanking = h("div");
  corpo.append(heroi, resumo, comoFunciona(ctx), secaoRanking(ctx, areaRanking, resumo));
  comEstados(heroi, () => api.rpc("minha_situacao"), (s) => heroi.appendChild(desenharHeroi(s, ctx)));
}

export function normalizarSituacao(s) {
  const r = Array.isArray(s) ? s[0] || {} : s || {};
  const itens = (r.itens || []).map((i) => ({
    recurso: i.recurso || i.nome || i.recurso_nome || "Recurso", icone: i.icone || null,
    meta: Number(i.meta ?? i.quantidade ?? 0), feito: Number(i.feito ?? 0), pendente: Number(i.pendente ?? 0),
    falta: Number(i.falta ?? Math.max(0, (i.meta ?? 0) - (i.feito ?? 0))),
  }));
  const falta = Number(r.falta ?? itens.reduce((t, i) => t + i.falta, 0));
  const pendente = Number(r.pendente ?? itens.reduce((t, i) => t + i.pendente, 0));
  return { periodo: r.periodo || "semana", itens, falta, pendente, meta: Number(r.meta ?? itens.reduce((t, i) => t + i.meta, 0)), status: r.status || null };
}

function desenharHeroi(bruto, ctx) {
  const s = normalizarSituacao(bruto);
  const quando = ROTULO_PERIODO[s.periodo] || "no período";
  if (!s.meta && !s.itens.length) {
    return h("section", { class: "lobo-card lobo-card-vazio" },
      h("p", { class: "lobo-rotulo" }, "Sem meta definida"),
      h("p", { class: "fraco" }, `A liderança ainda não definiu a meta ${quando}. Quando definir, o que falta aparece aqui.`),
      h("a", { class: "botao botao-cheio", href: "#registrar" }, "Registrar entrega"));
  }
  const fechou = s.falta <= 0;
  const itens = s.itens.filter((i) => i.meta > 0);

  return h("section", { class: `lobo-card${fechou ? " fechou" : ""}`, "aria-labelledby": "heroi-rotulo" },
    h("div", { class: "lobo-topo" },
      h("h2", { class: "lobo-rotulo", id: "heroi-rotulo" }, fechou ? `Meta fechada ${quando}` : `O que falta ${quando}`),
      s.pendente ? h("p", { class: "lobo-pendente" }, `${num(s.pendente)} esperando aprovação`) : null),
    itens.length ? h("ul", { class: "lobo-recursos" }, itens.map((i) => {
      const pct = Math.min(100, Math.round((i.feito / i.meta) * 100));
      const ok = !i.falta;
      const barra = h("span");
      barra.style.setProperty("--pct", `${pct}%`);
      return h("li", { class: `lobo-recurso${ok ? " ok" : ""}` },
        h("div", { class: "lobo-recurso-linha" },
          h("span", { class: "lobo-recurso-nome" }, iconeRecurso(i, ctx), h("span", null, i.recurso)),
          ok ? h("span", { class: "lobo-recurso-ok" }, "Fechado")
             : h("span", { class: "lobo-recurso-falta" }, contarAte(h("strong", { class: "numero" }, num(i.falta)), i.falta), h("small", null, "faltam"))),
        h("div", { class: "trilho", role: "progressbar", "aria-label": `${i.recurso}: ${num(i.feito)} de ${num(i.meta)}`, "aria-valuenow": String(pct), "aria-valuemin": "0", "aria-valuemax": "100" }, barra),
        h("p", { class: "lobo-recurso-sub" }, `${num(i.feito)} de ${num(i.meta)} entregue`));
    })) : null,
    fechou
      ? h("a", { class: "botao botao-fantasma botao-cheio", href: "#entregas" }, "Ver minhas entregas")
      : h("a", { class: "botao botao-cheio", href: "#registrar" }, "Registrar entrega"));
}

function comoFunciona(ctx) {
  const diaria = ctx.cla.config?.meta_periodo === "diaria";
  return h("details", { class: "como-funciona" },
    h("summary", null, "Como funciona"),
    h("ul", null,
      h("li", null, diaria ? "A meta zera à meia-noite." : "A meta vale para a semana inteira e zera no domingo."),
      h("li", null, "Só conta entrega aprovada por um oficial. Enquanto espera, aparece como pendente."),
      h("li", null, "O ranking soma tudo o que cada um entregou. Empatou? Fica na frente quem chegou primeiro a esse total."),
      h("li", null, "Errou um número? Corrige em Minhas entregas. A entrega antiga fica no histórico."),
      h("li", null, "A meta só muda quando a liderança muda. O site nunca mexe nela sozinho.")));
}

function secaoRanking(ctx, area, resumo) {
  const periodo = (ctx.cla.config?.meta_periodo === "diaria") ? "dia" : "semana";
  let atual = periodo;
  const bDia = h("button", { type: "button", "aria-pressed": "false" }, "Hoje");
  const bSem = h("button", { type: "button", "aria-pressed": "false" }, "Semana");
  let fichas = null;
  const carregar = () => {
    bDia.setAttribute("aria-pressed", String(atual === "dia"));
    bSem.setAttribute("aria-pressed", String(atual === "semana"));
    comEstados(area, async () => {
      const [lista, membros] = await Promise.all([
        api.rpc("ranking", { p_periodo: atual, p_ref: hojeISO() }),
        fichas ? fichas : api.ler("membros_publico", { select: "id, patente, id_oxide" }).catch(() => []),
      ]);
      fichas = membros;
      return { lista: lista || [], membros: membros || [] };
    }, ({ lista, membros }) => desenharRanking(area, lista, membros, ctx, resumo, atual));
  };
  bDia.addEventListener("click", () => { atual = "dia"; carregar(); });
  bSem.addEventListener("click", () => { atual = "semana"; carregar(); });
  carregar();
  return h("section", { class: "secao ranking", "aria-labelledby": "t-ranking" },
    h("div", { class: "secao-cabeca" },
      h("h2", { id: "t-ranking" }, "Ranking"),
      h("div", { class: "segmentos segmentos-compacto", role: "group", "aria-label": "Período do ranking" }, bDia, bSem)),
    area);
}

function medalha(pos) {
  const svg = document.createElementNS(SVG, "svg");
  svg.setAttribute("viewBox", "0 0 24 24");
  svg.setAttribute("class", `medalha medalha-${pos}`);
  svg.setAttribute("aria-hidden", "true");
  const fita = document.createElementNS(SVG, "path");
  fita.setAttribute("d", "M7 2h4l2 6H9zM13 2h4l-2 6h-4z");
  fita.setAttribute("class", "medalha-fita");
  const disco = document.createElementNS(SVG, "circle");
  disco.setAttribute("cx", "12"); disco.setAttribute("cy", "15"); disco.setAttribute("r", "6.5");
  disco.setAttribute("class", "medalha-disco");
  const n = document.createElementNS(SVG, "text");
  n.setAttribute("x", "12"); n.setAttribute("y", "18.2"); n.setAttribute("text-anchor", "middle");
  n.setAttribute("class", "medalha-n");
  n.textContent = String(pos);
  svg.append(fita, disco, n);
  return svg;
}

/** Quanto falta, em cada recurso, para passar quem está logo acima. */
function passarPorRecurso(eu, acima, ctx) {
  const meu = new Map((eu.itens || []).map((i) => [i.recurso_id, Number(i.qtd) || 0]));
  const faltas = (acima.itens || [])
    .map((i) => ({ ...i, falta: (Number(i.qtd) || 0) - (meu.get(i.recurso_id) || 0) + 1 }))
    .filter((i) => i.falta > 0);
  return h("div", { class: "resumo-celula resumo-passar" },
    h("span", { class: "resumo-txt" }, `Para passar `, h("strong", { translate: "no" }, acima.nick)),
    faltas.length
      ? h("ul", { class: "passar-lista" }, faltas.map((i) => h("li", null, iconeRecurso(i, ctx), h("strong", { class: "numero" }, num(i.falta)), h("span", null, i.recurso))))
      : h("span", { class: "resumo-num" }, num(Math.max(0, (acima.total ?? 0) - (eu.total ?? 0)) + 1)));
}

function desenharRanking(area, lista, membros, ctx, resumo, periodo) {
  limpar(area);
  if (!lista.length) { area.appendChild(vazio("Ninguém entregou ainda", "A primeira entrega aprovada abre o ranking.")); resumo.hidden = true; return; }
  const porId = new Map((membros || []).map((m) => [m.id, m]));
  const eu = ctx.membro?.id;
  const minha = lista.findIndex((r) => r.membro_id === eu);

  // Resumo: sua posição e quanto falta para subir (só aparece se você está no ranking)
  limpar(resumo);
  if (minha >= 0) {
    const pos = lista[minha].posicao ?? minha + 1;
    const acima = minha > 0 ? lista[minha - 1] : null;
    resumo.append(
      h("div", { class: "resumo-celula" }, h("span", { class: "resumo-num" }, `${pos}º`), h("span", { class: "resumo-txt" }, periodo === "dia" ? "sua posição hoje" : "sua posição na semana")),
      acima ? passarPorRecurso(lista[minha], acima, ctx)
            : h("div", { class: "resumo-celula" }, h("span", { class: "resumo-num" }, "Topo"), h("span", { class: "resumo-txt" }, "ninguém na sua frente")));
    resumo.hidden = false;
  } else resumo.hidden = true;

  area.appendChild(h("ol", { class: "ranking-lista", "aria-label": "Ranking de entregas" }, lista.map((r, i) => {
    const pos = r.posicao ?? i + 1;
    const total = r.total ?? r.feito ?? 0;
    const m = porId.get(r.membro_id) || {};
    const souEu = r.membro_id === eu;
    return h("li", { class: `ranking-linha${souEu ? " eu" : ""}${pos <= 3 ? " podio" : ""}` },
      h("span", { class: "ranking-pos" }, pos <= 3 ? medalha(pos) : h("span", { class: "ranking-n" }, String(pos)), h("span", { class: "so-leitor" }, `${pos}º lugar`)),
      h("div", { class: "ranking-quem" },
        h("div", { class: "ranking-nome" }, h("span", { translate: "no" }, r.nick), souEu ? h("span", { class: "selo selo-voce" }, "você") : null),
        h("div", { class: "ranking-meta" },
          m.patente ? h("span", { class: "selo selo-patente" }, m.patente) : null,
          m.id_oxide ? h("span", { class: "ranking-id", translate: "no" }, m.id_oxide) : null)),
      h("span", { class: "ranking-total" }, num(total)));
  })));
}

/** Número grande sobe de 0 até o valor na primeira vez que aparece (respeita "reduzir movimento"). */
function contarAte(el, alvo) {
  if (!alvo || matchMedia("(prefers-reduced-motion: reduce)").matches) return el;
  const dur = 700, t0 = performance.now(), fim = Number(alvo);
  el.textContent = num(0);
  const passo = (t) => {
    const p = Math.min(1, (t - t0) / dur);
    el.textContent = num(Math.round(fim * (1 - Math.pow(1 - p, 3))));
    if (p < 1) requestAnimationFrame(passo);
  };
  requestAnimationFrame(passo);
  return el;
}
