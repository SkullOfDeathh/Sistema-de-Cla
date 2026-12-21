// Registrar entrega (itens por recurso + print opcional com OCR de números).
// #registrar/<id> = corrigir: gera entrega NOVA e anula a antiga (corrigir_entrega). Nada se apaga.
import * as api from "../api.js";
import { h, tela, campo, vazio, ocupado, avisar, marcarErro, num, comEstados, limpar, mensagemErro, icone } from "../ui.js";
import { recursosAtivos, campoPrint, avisoPrintRepetido, iconeRecurso } from "./_comum.js";

export async function render(main, ctx, param) {
  const corrigindo = !!param;
  const { raiz, corpo } = tela(corrigindo ? "Corrigir entrega" : "Registrar entrega",
    corrigindo ? "A entrega antiga fica no histórico como anulada. Esta entra no lugar, pendente." : "Só conta depois que um oficial aprovar.");
  main.appendChild(raiz);
  const area = h("div");
  corpo.appendChild(area);
  comEstados(area, async () => {
    const [recursos, original, situacao] = await Promise.all([
      recursosAtivos(),
      corrigindo ? api.ler("entregas", { select: "*", filtros: [["id", "eq", param]], um: true }) : null,
      api.rpc("minha_situacao").catch(() => null),
    ]);
    return { recursos, original, situacao };
  }, ({ recursos, original, situacao }) => {
    if (!recursos.length) { area.appendChild(vazio("Nenhum recurso cadastrado", "A liderança precisa cadastrar os recursos do farm em Metas.")); return; }
    if (corrigindo && !original) { area.appendChild(vazio("Entrega não encontrada", "Volta para Minhas entregas.", h("a", { class: "botao botao-fantasma botao-pequeno", href: "#entregas" }, "Minhas entregas"))); return; }
    if (corrigindo && original.status === "aprovado") { area.appendChild(vazio("Entrega já aprovada", "Para corrigir uma entrega aprovada, chama um oficial.")); return; }
    area.appendChild(formulario(ctx, recursos, original, situacao));
  });
}

function faltaPorRecurso(situacao) {
  const r = Array.isArray(situacao) ? situacao[0] || {} : situacao || {};
  const mapa = new Map();
  for (const i of r.itens || []) if (Number(i.meta) > 0) mapa.set(i.recurso_id, { meta: Number(i.meta), falta: Number(i.falta ?? 0) });
  return mapa;
}

function confirmacao(ctx, itens, recursos, corrigiu) {
  const nome = new Map(recursos.map((r) => [r.id, r]));
  const painel = h("section", { class: "confirmacao", role: "status", "aria-live": "polite", tabindex: "-1" },
    h("div", { class: "carimbo", "aria-hidden": "true" }, icone("aprovar")),
    h("h2", null, corrigiu ? "Correção enviada" : "Entrega enviada"),
    h("p", { class: "fraco" }, "Fica pendente até um oficial aprovar. Só então conta na meta."),
    h("ul", { class: "confirmacao-itens" }, itens.map((i) => h("li", null,
      h("span", { class: "lobo-item-nome" }, iconeRecurso(nome.get(i.recurso_id), ctx), h("span", null, nome.get(i.recurso_id)?.nome || "Recurso")),
      h("strong", { class: "numero" }, num(i.qtd))))),
    h("div", { class: "acoes acoes-cheias" },
      h("a", { class: "botao botao-cheio", href: "#entregas" }, "Ver minhas entregas"),
      h("a", { class: "botao botao-fantasma", href: "#hoje" }, "Voltar para Hoje")));
  return painel;
}

function formulario(ctx, recursos, original, situacao) {
  const faltas = faltaPorRecurso(situacao);
  const valores = new Map((original?.itens || []).map((i) => [i.recurso_id, i.qtd]));
  const entradas = recursos.map((r) => h("input", { type: "text", inputmode: "numeric", name: `qtd-${r.id}`, autocomplete: "off", placeholder: "0", value: valores.get(r.id) ?? "", dataset: { recurso: r.id } }));
  entradas.forEach((i) => i.addEventListener("input", () => { i.value = i.value.replace(/\D/g, "").slice(0, 9); ctx.sujo = true; atualizarTotal(); }));
  const total = h("p", { class: "registrar-total", "aria-live": "polite" });
  const restos = new Map();
  const atualizarTotal = () => {
    const t = entradas.reduce((s, i) => s + (Number(i.value) || 0), 0);
    total.textContent = t ? `Total desta entrega: ${num(t)}` : "Digita pelo menos um recurso.";
    entradas.forEach((i) => {
      const f = faltas.get(i.dataset.recurso);
      const el = restos.get(i.dataset.recurso);
      if (!el) return;
      if (!f) { el.textContent = "sem meta"; el.className = "resto fraco"; return; }
      const sobra = f.falta - (Number(i.value) || 0);
      el.textContent = sobra > 0 ? `faltariam ${num(sobra)}` : "fecha a meta";
      el.className = `resto${sobra > 0 ? "" : " fecha"}`;
    });
  };
  const PASSO = 100;
  const linhaRecurso = (r, k) => {
    const inp = entradas[k];
    inp.setAttribute("aria-label", r.nome);
    const mudar = (d) => {
      inp.value = String(Math.max(0, (Number(inp.value) || 0) + d)); ctx.sujo = true; atualizarTotal();
      if (!matchMedia("(prefers-reduced-motion: reduce)").matches) inp.animate([{ transform: `translateY(${d > 0 ? -3 : 3}px)`, color: "var(--destaque-texto)" }, { transform: "none" }], { duration: 180, easing: "cubic-bezier(0.23, 1, 0.32, 1)" });
    };
    const resto = h("span", { class: "resto" });
    restos.set(r.id, resto);
    return h("div", { class: "passo-linha" },
      h("label", { class: "passo-nome", for: inp.id || (inp.id = `qtd-${r.id}`) }, iconeRecurso(r, ctx), h("span", null, r.nome), resto),
      h("div", { class: "passo" },
        h("button", { type: "button", class: "passo-botao", "aria-label": `Tirar ${PASSO} de ${r.nome}`, onclick: () => mudar(-PASSO) }, "−"),
        inp,
        h("button", { type: "button", class: "passo-botao", "aria-label": `Somar ${PASSO} em ${r.nome}`, onclick: () => mudar(PASSO) }, "+")));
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
        const painel = confirmacao(ctx, itens, recursos, !!original);
        form.replaceWith(painel);
        window.scrollTo(0, 0);
        painel.focus({ preventScroll: true });
      } catch (e) {
        msg.textContent = mensagemErro(e);
        msg.hidden = false;
      }
    }, "Enviando…");
  } },
    h("fieldset", { class: "sem-borda form" },
      h("legend", { class: "rotulo" }, h("strong", null, "Quanto você entregou")),
      h("div", { class: "passos-lista" }, recursos.map((r, k) => linhaRecurso(r, k)))),
    total,
    original ? null : print.el,
    chips,
    original ? campo("O que mudou", motivo) : null,
    msg,
    enviar);
  atualizarTotal();
  return form;
}
