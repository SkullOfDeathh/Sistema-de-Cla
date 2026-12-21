// Hoje: quanto falta (minha_situacao) + ranking do dia/semana (ranking). Falta é calculada no banco.
import * as api from "../api.js";
import { h, tela, comEstados, vazio, num, limpar, hojeISO } from "../ui.js";
import { iconeRecurso } from "./_comum.js";

const ROTULO_PERIODO = { dia: "hoje", semana: "nesta semana", semanal: "nesta semana", diaria: "hoje" };

export async function render(main, ctx) {
  const { raiz, corpo } = tela("Hoje");
  main.appendChild(raiz);
  const heroi = h("div");
  const areaRanking = h("div");
  corpo.append(heroi, secaoRanking(ctx, areaRanking));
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
    return vazio("Sem meta definida", `A liderança ainda não definiu a meta ${quando}. Quando definir, aparece aqui.`,
      h("a", { class: "botao botao-fantasma botao-pequeno", href: "#registrar" }, "Registrar entrega mesmo assim"));
  }
  const fechou = s.falta <= 0;
  return h("section", { class: "heroi", "aria-labelledby": "heroi-rotulo" },
    h("p", { class: "heroi-rotulo", id: "heroi-rotulo" }, fechou ? `Meta fechada ${quando}` : `Falta ${quando}`),
    h("p", { class: `heroi-numero${fechou ? " zerado" : ""}` }, fechou ? "✓" : num(s.falta)),
    s.pendente ? h("p", { class: "fraco" }, `${num(s.pendente)} aguardando aprovação — ainda não contou.`) : null,
    h("div", { class: "heroi-itens" }, s.itens.map((i) => {
      const pct = i.meta ? Math.min(100, Math.round((i.feito / i.meta) * 100)) : 0;
      const barra = h("span");
      barra.style.setProperty("width", `${pct}%`);
      return h("div", { class: "item-meta" },
        h("span", null, iconeRecurso(i, ctx), " ", i.recurso),
        h("span", { class: "numero fraco pequeno" }, i.falta ? `faltam ${num(i.falta)} de ${num(i.meta)}` : `${num(i.meta)} ✓`),
        h("div", { class: `barra-progresso${pct >= 100 ? " cheia" : ""}`, role: "progressbar", "aria-label": i.recurso, "aria-valuenow": String(pct), "aria-valuemin": "0", "aria-valuemax": "100" }, barra));
    })),
    fechou ? null : h("a", { class: "botao botao-cheio", href: "#registrar" }, "Registrar entrega"));
}

function secaoRanking(ctx, area) {
  const periodo = (ctx.cla.config?.meta_periodo === "diaria") ? "dia" : "semana";
  let atual = periodo;
  const bDia = h("button", { type: "button", "aria-pressed": "false" }, "Hoje");
  const bSem = h("button", { type: "button", "aria-pressed": "false" }, "Semana");
  const carregar = () => {
    bDia.setAttribute("aria-pressed", String(atual === "dia"));
    bSem.setAttribute("aria-pressed", String(atual === "semana"));
    comEstados(area, () => api.rpc("ranking", { p_periodo: atual, p_ref: hojeISO() }), (lista) => desenharRanking(area, lista || [], ctx));
  };
  bDia.addEventListener("click", () => { atual = "dia"; carregar(); });
  bSem.addEventListener("click", () => { atual = "semana"; carregar(); });
  carregar();
  return h("section", { class: "secao", "aria-labelledby": "t-ranking" },
    h("h2", { id: "t-ranking" }, "Ranking"),
    h("div", { class: "segmentos", role: "group", "aria-label": "Período do ranking" }, bDia, bSem),
    area);
}

function desenharRanking(area, lista, ctx) {
  limpar(area);
  if (!lista.length) { area.appendChild(vazio("Ninguém entregou ainda", "A primeira entrega aprovada abre o ranking.")); return; }
  const eu = ctx.membro?.id;
  area.appendChild(h("ol", { class: "lista", "aria-label": "Ranking de entregas" }, lista.map((r, i) => {
    const pos = r.posicao ?? i + 1;
    const total = r.total ?? r.feito ?? 0;
    return h("li", null, h("div", { class: `linha com-pos${r.membro_id === eu ? " eu" : ""}` },
      h("span", { class: "linha-pos", "aria-hidden": "true" }, String(pos)),
      h("div", { class: "linha-principal" },
        h("div", { class: "linha-titulo", translate: "no" }, r.nick, r.membro_id === eu ? h("span", { class: "fraco pequeno" }, " (você)") : null),
        Array.isArray(r.itens) && r.itens.length ? h("div", { class: "linha-sub" }, r.itens.map((i) => `${num(i.qtd)} ${i.recurso || i.nome || ""}`.trim()).join(" · ")) : null),
      h("span", { class: "linha-lado numero" }, h("span", { class: "so-leitor" }, `${pos}º lugar, `), num(total))));
  })));
}
