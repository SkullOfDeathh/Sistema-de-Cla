// Clan Battle: batalhas, pontos e recompensas por membro + ranking.
import * as api from "../api.js";
import { h, tela, comEstados, vazio, campo, ocupado, avisar, falhou, marcarErro, dataHora, selecao, num } from "../ui.js";
import { botaoComMotivo, membrosAtivos, mapaNicks, campoPrint, avisoPrintRepetido, paraISO, localAgora } from "./_comum.js";

const RES = { vitoria: "Vitória", derrota: "Derrota", empate: "Empate", outro: "Outro" };

export async function render(main, ctx) {
  const { raiz, corpo } = tela("Clan Battle");
  main.appendChild(raiz);
  const area = h("div");
  corpo.appendChild(area);
  const aoFim = () => ctx.ir("battle");
  comEstados(area, async () => {
    const [ranking, batalhas, pontos, membros] = await Promise.all([
      api.rpc("battle_ranking", { p_desde: null }),
      api.ler("batalhas", { select: "*", ordem: [["quando", false]], limite: 20 }),
      api.ler("batalha_pontos", { select: "batalha_id, membro_id, pontos, recompensa" }),
      membrosAtivos(),
    ]);
    return { ranking: ranking || [], batalhas, pontos, membros };
  }, ({ ranking, batalhas, pontos, membros }) => {
    const nick = mapaNicks(membros);
    area.appendChild(h("section", { class: "secao" }, h("h2", null, "Ranking de pontos"),
      ranking.length ? h("ol", { class: "lista" }, ranking.map((r, i) => h("li", null, h("div", { class: `linha com-pos${r.membro_id === ctx.membro?.id ? " eu" : ""}` },
        h("span", { class: "linha-pos", "aria-hidden": "true" }, String(i + 1)),
        h("div", { class: "linha-principal" }, h("div", { class: "linha-titulo" }, r.nick), h("div", { class: "linha-sub" }, `${r.batalhas} batalha(s)`)),
        h("span", { class: "linha-lado numero" }, num(r.pontos)))))) : vazio("Sem pontos ainda", "Registra a primeira batalha.")));
    if (ctx.pode("battle_gerenciar")) area.appendChild(formBatalha(ctx, membros, aoFim));
    area.appendChild(h("section", { class: "secao" }, h("h2", null, "Batalhas"),
      batalhas.length ? h("ul", { class: "lista" }, batalhas.map((b) => h("li", null, h("article", { class: "secao pedido" },
        h("div", { class: "secao-titulo" }, h("h3", null, `Contra ${b.adversario}`), h("span", { class: `selo ${b.status === "anulada" ? "selo-neutro" : b.resultado === "vitoria" ? "selo-ok" : b.resultado === "derrota" ? "selo-perigo" : "selo-alerta"}` }, b.status === "anulada" ? "Anulada" : RES[b.resultado])),
        h("p", { class: "fraco pequeno" }, dataHora(b.quando), b.obs ? ` · ${b.obs}` : ""),
        h("p", { class: "pequeno" }, pontos.filter((p) => p.batalha_id === b.id).map((p) => `${nick(p.membro_id)}: ${num(p.pontos)}${p.recompensa ? ` (${p.recompensa})` : ""}`).join(" · ") || "Sem pontos lançados."),
        b.status !== "anulada" && ctx.pode("battle_gerenciar") ? botaoComMotivo({ rotulo: "Anular", titulo: "Anular batalha?", rpc: "anular_batalha", args: { p_batalha: b.id }, ok: "Batalha anulada.", aoFim }) : null)))) : vazio("Nenhuma batalha registrada", null)));
  });
}

function formBatalha(ctx, membros, aoFim) {
  const adv = h("input", { type: "text", name: "adversario", maxlength: "80", autocomplete: "off", placeholder: "Clã adversário…" });
  const quando = h("input", { type: "datetime-local", name: "quando", value: localAgora(0) });
  const res = selecao(Object.entries(RES), "vitoria", { name: "resultado" });
  const pts = membros.map((m) => h("input", { type: "text", inputmode: "numeric", name: `pts-${m.id}`, autocomplete: "off", placeholder: "0", dataset: { membro: m.id } }));
  pts.forEach((i) => i.addEventListener("input", () => { i.value = i.value.replace(/[^\d-]/g, "").slice(0, 8); }));
  const print = campoPrint(ctx, { rotulo: "Print do resultado (opcional)" });
  const salvar = h("button", { type: "submit", class: "botao botao-cheio" }, "Registrar batalha");
  return h("details", { class: "recolher" }, h("summary", null, "Registrar batalha"), h("div", null, h("form", { class: "form", novalidate: true, onsubmit: async (ev) => {
    ev.preventDefault();
    marcarErro(adv, null);
    if (!adv.value.trim()) { marcarErro(adv, "Digita o adversário."); adv.focus(); return; }
    const p_pontos = pts.filter((i) => i.value && i.value !== "-").map((i) => ({ membro_id: i.dataset.membro, pontos: Number(i.value) }));
    await ocupado(salvar, async () => {
      try {
        const p = await print.enviar();
        const r = await api.rpc("registrar_batalha", { p_quando: paraISO(quando.value), p_adversario: adv.value.trim(), p_resultado: res.value, p_pontos, p_obs: null, p_print_path: p.print_path, p_print_hash: p.print_hash, p_corrige: null });
        avisoPrintRepetido(r);
        avisar("Batalha registrada.");
        aoFim();
      } catch (e) { falhou(e); }
    });
  } }, h("div", { class: "grade-2" }, campo("Adversário", adv), campo("Resultado", res)), campo("Quando", quando),
    h("fieldset", { class: "sem-borda form" }, h("legend", { class: "rotulo" }, h("strong", null, "Pontos por membro")), h("div", { class: "grade-2" }, membros.map((m, k) => campo(m.nick, pts[k])))),
    print.el, salvar)));
}
