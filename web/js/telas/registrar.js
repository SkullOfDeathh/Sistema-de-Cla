// Registrar entrega (itens por recurso + print opcional com OCR de números).
// #registrar/<id> = corrigir: gera entrega NOVA e anula a antiga (corrigir_entrega). Nada se apaga.
import * as api from "../api.js";
import { h, tela, campo, vazio, ocupado, avisar, marcarErro, num, comEstados, limpar, mensagemErro } from "../ui.js";
import { recursosAtivos, campoPrint, avisoPrintRepetido, iconeRecurso } from "./_comum.js";

export async function render(main, ctx, param) {
  const corrigindo = !!param;
  const { raiz, corpo } = tela(corrigindo ? "Corrigir entrega" : "Registrar entrega",
    corrigindo ? "A entrega antiga fica no histórico como anulada. Esta entra no lugar, pendente." : "Só conta depois que um oficial aprovar.");
  main.appendChild(raiz);
  const area = h("div");
  corpo.appendChild(area);
  comEstados(area, async () => {
    const [recursos, original] = await Promise.all([
      recursosAtivos(),
      corrigindo ? api.ler("entregas", { select: "*", filtros: [["id", "eq", param]], um: true }) : null,
    ]);
    return { recursos, original };
  }, ({ recursos, original }) => {
    if (!recursos.length) { area.appendChild(vazio("Nenhum recurso cadastrado", "A liderança precisa cadastrar os recursos do farm em Metas.")); return; }
    if (corrigindo && !original) { area.appendChild(vazio("Entrega não encontrada", "Volta para Minhas entregas.", h("a", { class: "botao botao-fantasma botao-pequeno", href: "#entregas" }, "Minhas entregas"))); return; }
    if (corrigindo && original.status === "aprovado") { area.appendChild(vazio("Entrega já aprovada", "Para corrigir uma entrega aprovada, chama um oficial.")); return; }
    area.appendChild(formulario(ctx, recursos, original));
  });
}

function formulario(ctx, recursos, original) {
  const valores = new Map((original?.itens || []).map((i) => [i.recurso_id, i.qtd]));
  const entradas = recursos.map((r) => h("input", { type: "text", inputmode: "numeric", name: `qtd-${r.id}`, autocomplete: "off", placeholder: "0", value: valores.get(r.id) ?? "", dataset: { recurso: r.id } }));
  entradas.forEach((i) => i.addEventListener("input", () => { i.value = i.value.replace(/\D/g, "").slice(0, 9); ctx.sujo = true; atualizarTotal(); }));
  const total = h("p", { class: "fraco", "aria-live": "polite" });
  const atualizarTotal = () => {
    const t = entradas.reduce((s, i) => s + (Number(i.value) || 0), 0);
    total.textContent = t ? `Total: ${num(t)}` : "Digita pelo menos um recurso.";
  };
  const chips = h("div", { class: "acoes" });
  const print = campoPrint(ctx, {
    rotulo: "Print da entrega (opcional)",
    ajuda: "O print ajuda o oficial a conferir. Se der, os números são lidos sozinhos.",
    ocrNumeros: true,
    aoLerNumeros: (ocr) => {
      limpar(chips);
      // 1) número na mesma linha do nome do recurso ("Pedra x6000") vai direto para o campo dele
      const sem = (t) => t.normalize("NFD").replace(/[\u0300-\u036f]/g, "").toLowerCase();
      const sobra = [];
      const preenchidos = [];
      for (const n of ocr.numeros.filter((x) => x.valor > 0)) {
        const k = recursos.findIndex((r) => sem(n.contexto || "").includes(sem(r.nome)));
        if (k >= 0 && !entradas[k].value) { entradas[k].value = String(n.valor); preenchidos.push(recursos[k].nome); }
        else sobra.push(n.valor);
      }
      atualizarTotal();
      if (preenchidos.length) chips.appendChild(h("p", { class: "fraco pequeno" }, `Preenchido pelo print: ${preenchidos.join(", ")}. Confere antes de enviar.`));
      // 2) o resto vira botão: toca para usar no próximo campo vazio
      for (const v of sobra.slice(0, 8)) {
        chips.appendChild(h("button", { type: "button", class: "botao botao-fantasma botao-pequeno", "aria-label": `Usar ${num(v)} no próximo campo vazio`, onclick: (ev) => {
          const alvo = entradas.find((i) => !i.value);
          if (!alvo) { avisar("Todos os campos já têm número."); return; }
          alvo.value = String(v);
          ev.currentTarget.disabled = true;
          atualizarTotal();
        } }, num(v)));
      }
    },
  });
  const motivo = h("textarea", { name: "motivo", rows: "2", maxlength: "300", autocomplete: "off", placeholder: "Ex.: digitei madeira no lugar de pedra…" });
  const enviar = h("button", { type: "submit", class: "botao botao-cheio" }, original ? "Enviar correção" : "Enviar entrega");
  const msg = h("p", { class: "erro-campo", role: "alert", hidden: true });

  const form = h("form", { class: "form", novalidate: true, onsubmit: async (ev) => {
    ev.preventDefault();
    msg.hidden = true;
    marcarErro(motivo, null);
    const itens = entradas.map((i) => ({ recurso_id: i.dataset.recurso, qtd: Number(i.value) || 0 })).filter((i) => i.qtd > 0);
    if (!itens.length) { msg.textContent = "Digita a quantidade de pelo menos um recurso."; msg.hidden = false; entradas[0].focus(); return; }
    if (original && motivo.value.trim().length < 3) { marcarErro(motivo, "Escreve o que mudou."); motivo.focus(); return; }
    await ocupado(enviar, async () => {
      try {
        const p = await print.enviar();
        let r;
        if (original) {
          r = await api.rpc("corrigir_entrega", { p_entrega: original.id, p_itens: itens, p_motivo: motivo.value.trim() });
        } else {
          r = await api.rpc("registrar_entrega", { p_itens: itens, p_print_path: p.print_path, p_print_hash: p.print_hash, p_ocr: p.ocr ? { confianca: p.ocr.confianca, numeros: p.ocr.numeros.map((n) => n.valor) } : null, p_recebido_por: null });
        }
        if (typeof r === "string") {
          const nova = await api.ler("entregas", { select: "id, print_repetido", filtros: [["id", "eq", r]], um: true }).catch(() => null);
          avisoPrintRepetido(nova);
        } else avisoPrintRepetido(r);
        ctx.sujo = false;
        avisar(original ? "Correção enviada. Aguardando aprovação." : "Entrega enviada. Aguardando aprovação — ainda não contou.");
        ctx.ir("entregas");
      } catch (e) {
        msg.textContent = mensagemErro(e);
        msg.hidden = false;
      }
    }, "Enviando…");
  } },
    h("fieldset", { class: "sem-borda form" },
      h("legend", { class: "rotulo" }, h("strong", null, "Quanto você entregou")),
      h("div", { class: "grade-2" }, recursos.map((r, k) => campo([iconeRecurso(r, ctx), " ", r.nome], entradas[k])))),
    total,
    original ? null : print.el,
    chips,
    original ? campo("O que mudou", motivo) : null,
    msg,
    enviar);
  atualizarTotal();
  return form;
}
