// Loot de raid: lançar (data, alvo, participantes, itens, print), dividir (versões), aprovar (quem lançou não aprova).
import * as api from "../api.js";
import { h, tela, comEstados, vazio, campo, ocupado, avisar, falhou, marcarErro, num, data, seloStatus, hojeISO } from "../ui.js";
import { campoPrint, avisoPrintRepetido, membrosAtivos, mapaNicks, botaoComMotivo, botaoAcao, linhasItens } from "./_comum.js";

export async function render(main, ctx) {
  const { raiz, corpo } = tela("Loot de raid", "Loot só é dividido de vez depois da aprovação.");
  main.appendChild(raiz);
  const area = h("div");
  corpo.appendChild(area);
  const aoFim = () => ctx.ir("loot");
  comEstados(area, async () => {
    const [raids, parts, itens, divs, membros] = await Promise.all([
      api.ler("raids_loot", { select: "*", ordem: [["data", false], ["criado_em", false]], limite: 30 }),
      api.ler("raids_loot_participantes", { select: "raid_id, membro_id" }),
      api.ler("raids_loot_itens", { select: "raid_id, item, qtd" }),
      api.ler("loot_divisao_atual", { select: "raid_id, versao, membro_id, item, qtd" }),
      membrosAtivos(),
    ]);
    return { raids, parts, itens, divs, membros };
  }, ({ raids, parts, itens, divs, membros }) => {
    const nick = mapaNicks(membros);
    if (ctx.pode("loot_registrar")) area.appendChild(formLoot(ctx, membros, aoFim));
    if (!raids.length) { area.appendChild(vazio("Nenhum loot lançado", "Depois da raid, lança o loot aqui com o print.")); return; }
    area.appendChild(h("ul", { class: "lista" }, raids.map((r) => {
      const ps = parts.filter((p) => p.raid_id === r.id).map((p) => p.membro_id);
      const its = itens.filter((i) => i.raid_id === r.id);
      const dv = divs.filter((d) => d.raid_id === r.id);
      return h("li", null, h("article", { class: "secao pedido" },
        h("div", { class: "secao-titulo" }, h("h3", null, r.alvo), seloStatus(r.status)),
        h("p", { class: "fraco pequeno" }, `${data(r.data)} · lançado por ${nick(r.membro_id)}${r.obs ? ` · ${r.obs}` : ""}`),
        r.print_repetido ? h("p", null, h("span", { class: "selo selo-alerta" }, "Print repetido")) : null,
        h("p", null, h("strong", null, "Itens: "), its.map((i) => `${num(i.qtd)} ${i.item}`).join(", ") || "—"),
        h("p", null, h("strong", null, "Participantes: "), ps.map(nick).join(", ") || "—"),
        dv.length ? h("details", { class: "recolher" }, h("summary", null, `Divisão (versão ${dv[0].versao})`),
          h("div", null, h("ul", { class: "lista" }, ps.map((m) => h("li", null, h("div", { class: "linha" },
            h("span", { class: "linha-titulo" }, nick(m)),
            h("span", { class: "linha-lado numero" }, dv.filter((d) => d.membro_id === m).map((d) => `${num(d.qtd)} ${d.item}`).join(", ") || "nada"))))))) : h("p", { class: "fraco" }, "Sem divisão ainda."),
        r.status === "pendente" ? h("div", { class: "acoes" },
          ctx.pode("loot_registrar", "loot_aprovar") && ps.length ? botaoAcao({ rotulo: dv.length ? "Refazer divisão igual" : "Dividir igual", rpc: "dividir_loot", args: { p_raid: r.id, p_divisao: dividirIgual(its, ps) }, ok: "Divisão registrada (nova versão).", aoFim, confirmarTexto: resumoDivisao(its, ps) }) : null,
          ctx.pode("loot_aprovar") && r.membro_id !== ctx.membro?.id && !dv.length ? h("p", { class: "fraco pequeno" }, "Aprovar libera depois da divisão.") : null,
          ctx.pode("loot_aprovar") && r.membro_id !== ctx.membro?.id && dv.length ? [
            botaoAcao({ rotulo: "Aprovar", rpc: "decidir_loot", args: { p_raid: r.id, p_aprovar: true, p_motivo: null }, ok: "Loot aprovado.", classe: "botao botao-ok botao-pequeno", aoFim }),
            botaoComMotivo({ rotulo: "Recusar", titulo: "Recusar loot?", rpc: "decidir_loot", args: { p_raid: r.id, p_aprovar: false }, ok: "Loot recusado.", aoFim }),
          ] : null) : null,
        (r.status === "pendente" || r.status === "aprovado") && ctx.pode("loot_aprovar") ? botaoComMotivo({ rotulo: "Anular", titulo: "Anular este loot?", texto: "Fica no histórico como anulado.", rpc: "anular_loot", args: { p_raid: r.id }, ok: "Loot anulado.", aoFim }) : null));
    })));
  });
}

/** Divide cada item igualmente; a sobra vai, uma a uma, para os primeiros da lista. */
export function dividirIgual(itens, participantes) {
  const out = [];
  for (const it of itens) {
    const base = Math.floor(it.qtd / participantes.length);
    let sobra = it.qtd % participantes.length;
    for (const m of participantes) {
      const q = base + (sobra > 0 ? 1 : 0);
      if (sobra > 0) sobra--;
      if (q > 0) out.push({ membro_id: m, item: it.item, qtd: q });
    }
  }
  return out;
}
function resumoDivisao(itens, ps) {
  return `${ps.length} participante(s). ${itens.map((i) => `${num(i.qtd)} ${i.item} → ${num(Math.floor(i.qtd / ps.length))} cada${i.qtd % ps.length ? ` (+1 para ${i.qtd % ps.length})` : ""}`).join("; ")}. Fica registrada como nova versão.`;
}

function formLoot(ctx, membros, aoFim) {
  const dia = h("input", { type: "date", name: "data", value: hojeISO(), max: hojeISO() });
  const alvo = h("input", { type: "text", name: "alvo", maxlength: "80", autocomplete: "off", placeholder: "Ex.: base dos Lobos…" });
  const caixas = membros.map((m) => h("input", { type: "checkbox", name: "participante", value: m.id }));
  const itens = linhasItens({ rotuloItem: "Item", inicial: 2 });
  const obs = h("input", { type: "text", name: "obs", maxlength: "500", autocomplete: "off" });
  const print = campoPrint(ctx, { rotulo: "Print do loot (opcional)" });
  const enviar = h("button", { type: "submit", class: "botao botao-cheio" }, "Lançar loot");
  return h("details", { class: "recolher" }, h("summary", null, "Lançar loot de raid"), h("div", null, h("form", { class: "form", novalidate: true, oninput: () => { ctx.sujo = true; }, onsubmit: async (ev) => {
    ev.preventDefault();
    marcarErro(alvo, null);
    const ps = caixas.filter((c) => c.checked).map((c) => c.value);
    const its = itens.valores();
    if (!alvo.value.trim()) { marcarErro(alvo, "Digita o alvo da raid."); alvo.focus(); return; }
    if (!ps.length) { avisar("Marca quem participou.", "erro"); caixas[0]?.focus(); return; }
    if (!its.length) { avisar("Digita pelo menos um item com quantidade.", "erro"); return; }
    await ocupado(enviar, async () => {
      try {
        const p = await print.enviar();
        const r = await api.rpc("registrar_loot", { p_data: dia.value, p_alvo: alvo.value.trim(), p_participantes: ps, p_itens: its, p_print_path: p.print_path, p_print_hash: p.print_hash, p_obs: obs.value.trim() || null, p_corrige: null });
        avisoPrintRepetido(r);
        ctx.sujo = false;
        avisar("Loot lançado. Agora divide e um oficial aprova.");
        aoFim();
      } catch (e) { falhou(e); }
    }, "Lançando…");
  } },
    h("div", { class: "grade-2" }, campo("Data", dia), campo("Alvo", alvo)),
    h("fieldset", { class: "sem-borda" }, h("legend", { class: "rotulo" }, h("strong", null, "Quem participou")),
      membros.length ? membros.map((m, k) => h("label", { class: "marcador" }, caixas[k], h("span", { translate: "no" }, m.nick))) : h("p", { class: "fraco" }, "Sua patente não vê a lista de membros.")),
    itens.el, campo("Observação (opcional)", obs), print.el, enviar)));
}
