// Upkeep: meta separada do custo da base; contribuição com aprovação. Meta só muda quando a liderança define.
import * as api from "../api.js";
import { h, tela, comEstados, vazio, campo, ocupado, avisar, falhou, marcarErro, num, relativo, selecao, seloStatus, hojeISO } from "../ui.js";
import { botaoComMotivo, botaoAcao, campoPrint, avisoPrintRepetido, membrosAtivos, mapaNicks } from "./_comum.js";

const PER = { dia: "por dia", semana: "por semana", mes: "por mês" };

export async function render(main, ctx) {
  const { raiz, corpo } = tela("Upkeep da base", "Custo da base, separado da meta de farm.");
  main.appendChild(raiz);
  const area = h("div");
  corpo.appendChild(area);
  const aoFim = () => ctx.ir("upkeep");
  const g = ctx.pode("upkeep_gerenciar");
  comEstados(area, async () => {
    const [sit, contrib, membros] = await Promise.all([
      api.rpc("upkeep_situacao"),
      api.ler("upkeep_contribuicoes", { select: "*", ordem: [["criado_em", false]], limite: 40 }),
      membrosAtivos(),
    ]);
    return { sit: sit || [], contrib, nick: mapaNicks(membros) };
  }, ({ sit, contrib, nick }) => {
    if (!sit.length) area.appendChild(vazio("Sem meta de upkeep", g ? "Define o custo da base abaixo." : "A liderança ainda não definiu o upkeep."));
    for (const s of sit) {
      const pct = s.quantidade ? Math.min(100, Math.round((s.feito / s.quantidade) * 100)) : 0;
      const barra = h("span");
      barra.style.setProperty("width", `${pct}%`);
      area.appendChild(h("section", { class: "heroi" },
        h("p", { class: "heroi-rotulo" }, `${s.recurso} ${PER[s.periodo] || ""}`),
        h("p", { class: `heroi-numero${s.falta <= 0 ? " zerado" : ""}` }, s.falta <= 0 ? "✓" : num(s.falta)),
        h("p", { class: "fraco" }, `${s.falta <= 0 ? "Fechado" : "Falta"} · ${num(s.feito)} de ${num(s.quantidade)}${s.pendente ? ` · ${num(s.pendente)} aguardando aprovação` : ""}`),
        h("div", { class: `barra-progresso${pct >= 100 ? " cheia" : ""}`, role: "progressbar", "aria-label": s.recurso, "aria-valuenow": String(pct), "aria-valuemin": "0", "aria-valuemax": "100" }, barra),
        formContribuir(ctx, s, aoFim),
        g ? botaoComMotivo({ rotulo: "Encerrar meta", titulo: `Encerrar meta de ${s.recurso}?`, rpc: "encerrar_meta_upkeep", args: { p_meta: s.meta_id }, ok: "Meta encerrada.", aoFim }) : null));
    }
    if (g) area.appendChild(formMeta(aoFim));
    area.appendChild(h("section", { class: "secao" }, h("h2", null, "Contribuições"),
      contrib.length ? h("ul", { class: "lista" }, contrib.map((c) => h("li", null, h("div", { class: "linha" },
        h("div", { class: "linha-principal" }, h("div", { class: "linha-titulo numero" }, num(c.qtd)), h("div", { class: "linha-sub" }, `${nick(c.membro_id)} · ${relativo(c.criado_em)}${c.obs ? ` · ${c.obs}` : ""}`)),
        h("div", { class: "linha-lado acoes" }, seloStatus(c.status),
          g && c.status === "pendente" && c.membro_id !== ctx.membro?.id ? [
            botaoAcao({ rotulo: "Aprovar", rpc: "decidir_upkeep", args: { p_contribuicao: c.id, p_aprovar: true, p_motivo: null }, ok: "Aprovada.", classe: "botao botao-ok botao-pequeno", aoFim }),
            botaoComMotivo({ rotulo: "Recusar", titulo: "Recusar contribuição?", rpc: "decidir_upkeep", args: { p_contribuicao: c.id, p_aprovar: false }, ok: "Recusada.", aoFim }),
          ] : null,
          (c.status === "pendente" && c.membro_id === ctx.membro?.id) || (g && c.status === "aprovado") ? botaoComMotivo({ rotulo: "Anular", titulo: "Anular contribuição?", rpc: "anular_upkeep", args: { p_contribuicao: c.id }, ok: "Anulada.", aoFim }) : null))))) : vazio("Nenhuma contribuição", null)));
  });
}

function formContribuir(ctx, s, aoFim) {
  const qtd = h("input", { type: "text", inputmode: "numeric", name: `up-${s.meta_id}`, autocomplete: "off", placeholder: "0" });
  qtd.addEventListener("input", () => { qtd.value = qtd.value.replace(/\D/g, "").slice(0, 9); });
  const print = campoPrint(ctx, { rotulo: "Print (opcional)" });
  const enviar = h("button", { type: "submit", class: "botao botao-cheio" }, "Contribuir");
  return h("details", { class: "recolher" }, h("summary", null, "Contribuir"), h("div", null, h("form", { class: "form", novalidate: true, onsubmit: async (ev) => {
    ev.preventDefault();
    marcarErro(qtd, null);
    if (!Number(qtd.value)) { marcarErro(qtd, "Digita a quantidade."); qtd.focus(); return; }
    await ocupado(enviar, async () => {
      try {
        const p = await print.enviar();
        const r = await api.rpc("contribuir_upkeep", { p_meta: s.meta_id, p_qtd: Number(qtd.value), p_obs: null, p_print_path: p.print_path, p_print_hash: p.print_hash });
        avisoPrintRepetido(r);
        avisar("Contribuição enviada. Aguardando aprovação.");
        aoFim();
      } catch (e) { falhou(e); }
    });
  } }, campo(`Quanto de ${s.recurso}`, qtd), print.el, enviar)));
}

function formMeta(aoFim) {
  const recurso = h("input", { type: "text", name: "recurso", maxlength: "60", autocomplete: "off", placeholder: "Ex.: Metal…" });
  const qtd = h("input", { type: "text", inputmode: "numeric", name: "quantidade", autocomplete: "off" });
  const per = selecao(Object.entries(PER).map(([k, v]) => [k, v.replace(/^por /, "Por ")]), "semana", { name: "periodo" });
  const desde = h("input", { type: "date", name: "desde", value: hojeISO() });
  qtd.addEventListener("input", () => { qtd.value = qtd.value.replace(/\D/g, "").slice(0, 9); });
  const salvar = h("button", { type: "submit", class: "botao botao-cheio" }, "Salvar meta de upkeep");
  return h("details", { class: "recolher" }, h("summary", null, "Definir meta de upkeep"), h("div", null, h("form", { class: "form", novalidate: true, onsubmit: async (ev) => {
    ev.preventDefault();
    [recurso, qtd].forEach((i) => marcarErro(i, null));
    if (!recurso.value.trim()) { marcarErro(recurso, "Digita o recurso."); recurso.focus(); return; }
    if (!Number(qtd.value)) { marcarErro(qtd, "Digita a quantidade."); qtd.focus(); return; }
    await ocupado(salvar, async () => {
      try { await api.rpc("definir_meta_upkeep", { p_recurso: recurso.value.trim(), p_quantidade: Number(qtd.value), p_periodo: per.value, p_vigente_desde: desde.value }); avisar("Meta de upkeep salva."); aoFim(); }
      catch (e) { falhou(e); }
    });
  } }, h("p", { class: "fraco" }, "A meta só muda quando alguém salva aqui. Meta nova do mesmo recurso substitui a antiga, que fica no histórico."),
    h("div", { class: "grade-2" }, campo("Recurso", recurso), campo("Quantidade", qtd)), h("div", { class: "grade-2" }, campo("Período", per), campo("Vale a partir de", desde)), salvar)));
}
