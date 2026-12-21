// Cofre: saldo (só aprovados), lançar depósito/retirada, aprovar (quem lançou não decide), conferência e pedidos de craft.
import * as api from "../api.js";
import { h, tela, comEstados, vazio, campo, selecao, ocupado, avisar, falhou, marcarErro, num, dataHora, relativo, seloStatus, limpar } from "../ui.js";
import { campoPrint, avisoPrintRepetido, membrosAtivos, mapaNicks, botaoComMotivo, botaoAcao } from "./_comum.js";

export async function render(main, ctx) {
  const { raiz, corpo } = tela("Cofre", "Saldo conta só movimento aprovado. Nada se apaga: correção é anulação com motivo.");
  main.appendChild(raiz);
  const area = h("div");
  corpo.appendChild(area);
  const recarregar = () => ctx.ir("cofre");
  comEstados(area, async () => {
    const [saldo, movs, crafts, confs, membros] = await Promise.all([
      ctx.pode("cofre_ver") ? api.rpc("cofre_saldo") : [],
      api.ler("cofre_movimentos", { select: "*", ordem: [["criado_em", false]], limite: 60 }),
      api.ler("pedidos_craft", { select: "*", ordem: [["criado_em", false]], limite: 30 }),
      ctx.pode("cofre_ver") ? api.ler("cofre_conferencias", { select: "*", ordem: [["criado_em", false]], limite: 10 }) : [],
      membrosAtivos(),
    ]);
    return { saldo: saldo || [], movs, crafts, confs, nick: mapaNicks(membros) };
  }, ({ saldo, movs, crafts, confs, nick }) => {
    if (ctx.pode("cofre_ver")) area.appendChild(secaoSaldo(saldo));
    if (ctx.pode("cofre_registrar")) area.appendChild(formMovimento(ctx, saldo, recarregar));
    area.appendChild(secaoMovimentos(ctx, movs, nick, recarregar));
    area.appendChild(secaoCraft(ctx, crafts, nick, recarregar));
    if (ctx.pode("cofre_conferir")) area.appendChild(formConferencia(ctx, saldo, recarregar));
    if (ctx.pode("cofre_ver") && confs.length) area.appendChild(h("section", { class: "secao" }, h("h2", null, "Conferências"),
      h("ul", { class: "lista" }, confs.map((c) => h("li", null, h("div", { class: "linha" },
        h("div", { class: "linha-principal" }, h("div", { class: "linha-titulo" }, `Conferência de ${dataHora(c.criado_em)}`), h("div", { class: "linha-sub" }, `por ${nick(c.membro_id)}${c.obs ? ` · ${c.obs}` : ""}${c.status === "anulada" ? " · anulada" : ""}`)),
        h("span", { class: `selo ${c.total_divergencias ? "selo-alerta" : "selo-ok"}` }, c.total_divergencias ? `${c.total_divergencias} divergência(s)` : "Bateu")))))));
  });
}

function secaoSaldo(saldo) {
  return h("section", { class: "secao" }, h("h2", null, "Saldo"),
    saldo.length ? h("div", { class: "tabela-rolar" }, h("table", null,
      h("thead", null, h("tr", null, h("th", { scope: "col" }, "Item"), h("th", { scope: "col", class: "num" }, "Saldo"), h("th", { scope: "col", class: "num" }, "Último movimento"))),
      h("tbody", null, saldo.map((s) => h("tr", null, h("td", null, s.item), h("td", { class: "num" }, num(s.saldo)), h("td", { class: "num fraco" }, relativo(s.ultima_movimentacao)))))))
      : vazio("Cofre vazio", "O saldo aparece quando o primeiro depósito for aprovado."));
}

function formMovimento(ctx, saldo, aoFim) {
  const tipo = selecao([["deposito", "Depósito (coloquei no cofre)"], ["retirada", "Retirada (tirei do cofre)"]], "deposito", { name: "tipo" });
  const item = h("input", { type: "text", name: "item", maxlength: "60", autocomplete: "off", list: "itens-cofre", placeholder: "Ex.: C4…" });
  const qtd = h("input", { type: "text", inputmode: "numeric", name: "qtd", autocomplete: "off", placeholder: "0" });
  const motivo = h("input", { type: "text", name: "motivo", maxlength: "300", autocomplete: "off", placeholder: "Ex.: raid de sábado…" });
  const print = campoPrint(ctx, { rotulo: "Print do cofre (opcional)" });
  const enviar = h("button", { type: "submit", class: "botao botao-cheio" }, "Lançar movimento");
  qtd.addEventListener("input", () => { qtd.value = qtd.value.replace(/\D/g, "").slice(0, 9); });
  return h("details", { class: "recolher" }, h("summary", null, "Lançar depósito ou retirada"),
    h("div", null, h("form", { class: "form", novalidate: true, oninput: () => { ctx.sujo = true; }, onsubmit: async (ev) => {
      ev.preventDefault();
      [item, qtd, motivo].forEach((i) => marcarErro(i, null));
      let erro = null;
      if (!item.value.trim()) { marcarErro(item, "Digita o item."); erro ||= item; }
      if (!Number(qtd.value)) { marcarErro(qtd, "Digita a quantidade."); erro ||= qtd; }
      if (tipo.value === "retirada" && !motivo.value.trim()) { marcarErro(motivo, "Retirada exige motivo."); erro ||= motivo; }
      if (erro) { erro.focus(); return; }
      await ocupado(enviar, async () => {
        try {
          const p = await print.enviar();
          const r = await api.rpc("registrar_movimento_cofre", { p_tipo: tipo.value, p_item: item.value.trim(), p_qtd: Number(qtd.value), p_motivo: motivo.value.trim() || null, p_print_path: p.print_path, p_print_hash: p.print_hash });
          avisoPrintRepetido(r);
          ctx.sujo = false;
          avisar("Lançado. Outra pessoa com permissão aprova.");
          aoFim();
        } catch (e) { falhou(e); }
      }, "Lançando…");
    } },
      h("datalist", { id: "itens-cofre" }, saldo.map((s) => h("option", { value: s.item }))),
      campo("Tipo", tipo),
      h("div", { class: "grade-2" }, campo("Item", item), campo("Quantidade", qtd)),
      campo("Motivo", motivo, "Obrigatório na retirada."),
      print.el,
      enviar)));
}

function secaoMovimentos(ctx, movs, nick, aoFim) {
  const eu = ctx.membro?.id;
  return h("section", { class: "secao" }, h("h2", null, "Movimentos"),
    movs.length ? h("ul", { class: "lista" }, movs.map((m) => h("li", null, h("div", { class: "linha" },
      h("div", { class: "linha-principal" },
        h("div", { class: "linha-titulo numero" }, `${m.tipo === "retirada" ? "−" : "+"}${num(m.qtd)} ${m.item}`),
        h("div", { class: "linha-sub" }, `${nick(m.membro_id)} · ${dataHora(m.criado_em)}${m.motivo ? ` · ${m.motivo}` : ""}`),
        m.motivo_decisao ? h("div", { class: "linha-sub" }, `Decisão: ${m.motivo_decisao}`) : null,
        m.print_repetido ? h("div", { class: "linha-sub" }, h("span", { class: "selo selo-alerta" }, "Print repetido")) : null),
      h("div", { class: "linha-lado acoes" }, seloStatus(m.status),
        m.status === "pendente" && ctx.pode("cofre_aprovar") && m.membro_id !== eu ? [
          botaoAcao({ rotulo: "Aprovar", rpc: "decidir_movimento_cofre", args: { p_mov: m.id, p_aprovar: true, p_motivo: null }, ok: "Movimento aprovado.", classe: "botao botao-ok botao-pequeno", aoFim }),
          botaoComMotivo({ rotulo: "Recusar", titulo: "Recusar movimento?", rpc: "decidir_movimento_cofre", args: { p_mov: m.id, p_aprovar: false }, ok: "Movimento recusado.", aoFim }),
        ] : null,
        (m.status === "pendente" && m.membro_id === eu) || (m.status === "aprovado" && ctx.pode("cofre_aprovar"))
          ? botaoComMotivo({ rotulo: m.status === "pendente" ? "Cancelar" : "Anular", titulo: "Anular movimento?", texto: "Fica no histórico como anulado.", rpc: "anular_movimento_cofre", args: { p_mov: m.id }, ok: "Movimento anulado.", aoFim }) : null)))))
      : vazio("Nenhum movimento", "Depósitos e retiradas aparecem aqui."));
}

function secaoCraft(ctx, crafts, nick, aoFim) {
  const item = h("input", { type: "text", name: "craft_item", maxlength: "60", autocomplete: "off", placeholder: "Ex.: Colete blindado…" });
  const qtd = h("input", { type: "text", inputmode: "numeric", name: "craft_qtd", autocomplete: "off", value: "1" });
  const motivo = h("input", { type: "text", name: "craft_motivo", maxlength: "300", autocomplete: "off", placeholder: "Para quê…" });
  const pedir = h("button", { type: "submit", class: "botao botao-fantasma botao-cheio" }, "Pedir craft");
  const PROX = { aberto: [["aceito", "Aceitar"], ["recusado", "Recusar"]], aceito: [["pronto", "Ficou pronto"]], pronto: [["entregue", "Entreguei"]] };
  const ROT = { aberto: "Aberto", aceito: "Aceito", pronto: "Pronto", entregue: "Entregue", recusado: "Recusado", cancelado: "Cancelado" };
  return h("section", { class: "secao" }, h("h2", null, "Pedidos de craft"),
    crafts.length ? h("ul", { class: "lista" }, crafts.map((c) => h("li", null, h("div", { class: "linha" },
      h("div", { class: "linha-principal" }, h("div", { class: "linha-titulo" }, `${num(c.qtd)} ${c.item}`), h("div", { class: "linha-sub" }, `${nick(c.membro_id)} · ${relativo(c.criado_em)}${c.motivo ? ` · ${c.motivo}` : ""}`)),
      h("div", { class: "linha-lado acoes" }, h("span", { class: "selo selo-neutro" }, ROT[c.status] || c.status),
        ctx.pode("cofre_aprovar") ? (PROX[c.status] || []).map(([st, rot]) => botaoAcao({ rotulo: rot, rpc: "atualizar_craft", args: { p_pedido: c.id, p_status: st, p_obs: null }, ok: "Pedido atualizado.", aoFim })) : null,
        c.membro_id === ctx.membro?.id && ["aberto", "aceito"].includes(c.status) ? botaoAcao({ rotulo: "Cancelar", rpc: "atualizar_craft", args: { p_pedido: c.id, p_status: "cancelado", p_obs: null }, ok: "Pedido cancelado.", aoFim, confirmarTexto: "O pedido fica no histórico como cancelado." }) : null)))))
      : h("p", { class: "fraco" }, "Nenhum pedido de craft."),
    ctx.pode("cofre_registrar") ? h("details", { class: "recolher" }, h("summary", null, "Pedir um craft"), h("div", null, h("form", { class: "form", novalidate: true, onsubmit: async (ev) => {
      ev.preventDefault();
      marcarErro(item, null);
      if (!item.value.trim()) { marcarErro(item, "Digita o item."); item.focus(); return; }
      await ocupado(pedir, async () => {
        try { await api.rpc("pedir_craft", { p_item: item.value.trim(), p_qtd: Number(qtd.value) || 1, p_motivo: motivo.value.trim() || null }); avisar("Pedido de craft enviado."); aoFim(); }
        catch (e) { falhou(e); }
      });
    } }, h("div", { class: "grade-2" }, campo("Item", item), campo("Quantidade", qtd)), campo("Motivo (opcional)", motivo), pedir))) : null);
}

function formConferencia(ctx, saldo, aoFim) {
  const entradas = saldo.map((s) => {
    const i = h("input", { type: "text", inputmode: "numeric", name: `conf-${s.item}`, autocomplete: "off", placeholder: `no sistema: ${num(s.saldo)}`, dataset: { item: s.item } });
    i.addEventListener("input", () => { i.value = i.value.replace(/\D/g, "").slice(0, 9); });
    return i;
  });
  const obs = h("input", { type: "text", name: "obs", maxlength: "500", autocomplete: "off" });
  const print = campoPrint(ctx, { rotulo: "Print do cofre", ajuda: "Recomendado: é a prova da contagem." });
  const enviar = h("button", { type: "submit", class: "botao botao-cheio" }, "Registrar conferência");
  return h("details", { class: "recolher" }, h("summary", null, "Fazer conferência do cofre"), h("div", null,
    saldo.length ? h("form", { class: "form", novalidate: true, onsubmit: async (ev) => {
      ev.preventDefault();
      const itens = entradas.filter((i) => i.value !== "").map((i) => ({ item: i.dataset.item, qtd: Number(i.value) }));
      if (!itens.length) { avisar("Digita a contagem de pelo menos um item.", "erro"); entradas[0]?.focus(); return; }
      await ocupado(enviar, async () => {
        try {
          const p = await print.enviar();
          const r = await api.rpc("registrar_conferencia", { p_itens: itens, p_print_path: p.print_path, p_print_hash: p.print_hash, p_obs: obs.value.trim() || null });
          avisoPrintRepetido(r);
          avisar("Conferência registrada. Divergências aparecem na lista.");
          aoFim();
        } catch (e) { falhou(e); }
      });
    } },
      h("p", { class: "fraco" }, "Conta no jogo e digita o que tem de verdade. Divergência = contado − sistema."),
      h("div", { class: "grade-2" }, saldo.map((s, k) => campo(s.item, entradas[k]))),
      campo("Observação (opcional)", obs), print.el, enviar)
      : h("p", { class: "fraco" }, "Sem saldo para conferir ainda.")));
}
