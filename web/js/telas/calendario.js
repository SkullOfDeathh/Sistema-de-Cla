// Calendário do clã: eventos + confirmação de presença (vou / talvez / não vou). Evento não se apaga: cancela com motivo.
import * as api from "../api.js";
import { h, tela, comEstados, vazio, campo, ocupado, avisar, falhou, marcarErro, dataHora, selecao } from "../ui.js";
import { botaoComMotivo, paraISO, localAgora } from "./_comum.js";

const RESPOSTAS = [["vou", "Vou"], ["talvez", "Talvez"], ["nao_vou", "Não vou"]];

export async function render(main, ctx) {
  const { raiz, corpo } = tela("Calendário", "Confirma presença para a liderança se planejar.");
  main.appendChild(raiz);
  const area = h("div");
  corpo.appendChild(area);
  const aoFim = () => ctx.ir("calendario");
  comEstados(area, () => api.ler("calendario_resumo", { select: "*", ordem: [["inicio", true]] }), (eventos) => {
    if (ctx.pode("calendario_gerenciar")) area.appendChild(formEvento(ctx, aoFim));
    const agora = new Date().toISOString();
    const proximos = eventos.filter((e) => (e.fim || e.inicio) >= agora);
    const passados = eventos.filter((e) => (e.fim || e.inicio) < agora).reverse().slice(0, 10);
    area.appendChild(h("section", { class: "secao" }, h("h2", null, "Próximos"),
      proximos.length ? h("ul", { class: "lista" }, proximos.map((e) => h("li", null, cartao(ctx, e, aoFim)))) : vazio("Nenhum evento marcado", "Quando a liderança marcar, aparece aqui.")));
    if (passados.length) area.appendChild(h("details", { class: "recolher" }, h("summary", null, "Eventos passados"),
      h("div", null, h("ul", { class: "lista" }, passados.map((e) => h("li", null, h("div", { class: "linha" },
        h("div", { class: "linha-principal" }, h("div", { class: "linha-titulo" }, e.titulo), h("div", { class: "linha-sub" }, dataHora(e.inicio))),
        h("span", { class: "linha-lado fraco pequeno" }, `${e.vou} foram`))))))));
  });
}

function cartao(ctx, e, aoFim) {
  const botoes = RESPOSTAS.map(([v, rot]) => h("button", { type: "button", "aria-pressed": String(e.minha_resposta === v), onclick: async (ev) => {
    const b = ev.currentTarget;
    await ocupado(b, async () => {
      try { await api.rpc("confirmar_presenca", { p_evento: e.id, p_resposta: v }); avisar(`Resposta salva: ${rot}.`); aoFim(); }
      catch (err) { falhou(err); }
    }, "…");
  } }, rot));
  return h("article", { class: "secao pedido" },
    h("div", { class: "secao-titulo" }, h("h3", null, e.titulo), h("small", null, e.tipo && e.tipo !== "outro" ? e.tipo : "")),
    h("p", null, h("strong", null, dataHora(e.inicio)), e.fim ? ` até ${dataHora(e.fim)}` : "", e.local ? ` · ${e.local}` : ""),
    e.cancelado ? h("p", null, h("span", { class: "selo selo-perigo" }, "Cancelado"), e.motivo_cancelamento ? ` ${e.motivo_cancelamento}` : "") : null,
    e.descricao ? h("p", { class: "fraco" }, e.descricao) : null,
    h("p", { class: "fraco pequeno" }, `${e.vou} vão · ${e.talvez} talvez · ${e.nao_vou} não vão`),
    e.cancelado ? null : h("div", { class: "segmentos", role: "group", "aria-label": `Sua presença em ${e.titulo}` }, botoes),
    !e.cancelado && ctx.pode("calendario_gerenciar") ? botaoComMotivo({ rotulo: "Cancelar evento", titulo: `Cancelar ${e.titulo}?`, texto: "Todo mundo vê que foi cancelado.", rpc: "cancelar_evento_cla", args: { p_evento: e.id }, ok: "Evento cancelado.", aoFim }) : null);
}

function formEvento(ctx, aoFim) {
  const titulo = h("input", { type: "text", name: "titulo", maxlength: "80", autocomplete: "off", placeholder: "Ex.: Raid de domingo…" });
  const tipo = selecao([["raid", "Raid"], ["farm", "Farm em grupo"], ["reuniao", "Reunião"], ["defesa", "Defesa"], ["outro", "Outro"]], "raid", { name: "tipo" });
  const inicio = h("input", { type: "datetime-local", name: "inicio", value: localAgora(24) });
  const fim = h("input", { type: "datetime-local", name: "fim" });
  const local = h("input", { type: "text", name: "local", maxlength: "80", autocomplete: "off", placeholder: "Ex.: servidor BR-2…" });
  const desc = h("textarea", { name: "descricao", maxlength: "1000", rows: "3", autocomplete: "off" });
  const criar = h("button", { type: "submit", class: "botao botao-cheio" }, "Marcar evento");
  return h("details", { class: "recolher" }, h("summary", null, "Marcar evento"), h("div", null, h("form", { class: "form", novalidate: true, oninput: () => { ctx.sujo = true; }, onsubmit: async (ev) => {
    ev.preventDefault();
    [titulo, fim].forEach((i) => marcarErro(i, null));
    if (!titulo.value.trim()) { marcarErro(titulo, "Digita o título."); titulo.focus(); return; }
    if (fim.value && fim.value < inicio.value) { marcarErro(fim, "O fim vem depois do início."); fim.focus(); return; }
    await ocupado(criar, async () => {
      try {
        await api.rpc("criar_evento_cla", { p_titulo: titulo.value.trim(), p_inicio: paraISO(inicio.value), p_fim: paraISO(fim.value), p_descricao: desc.value.trim() || null, p_local: local.value.trim() || null, p_tipo: tipo.value });
        ctx.sujo = false;
        avisar("Evento marcado.");
        aoFim();
      } catch (e) { falhou(e); }
    });
  } }, campo("Título", titulo), campo("Tipo", tipo), h("div", { class: "grade-2" }, campo("Começa", inicio), campo("Termina (opcional)", fim)), campo("Local (opcional)", local), campo("Detalhes (opcional)", desc), criar)));
}
