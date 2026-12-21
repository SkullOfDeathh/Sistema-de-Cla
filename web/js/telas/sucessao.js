// Sucessão: segundo em comando (só o líder supremo define) + registro de decisões da liderança.
import * as api from "../api.js";
import { h, tela, comEstados, vazio, campo, ocupado, avisar, falhou, marcarErro, dataLonga, dataHora, selecao, confirmar } from "../ui.js";
import { botaoComMotivo, membrosAtivos, mapaNicks } from "./_comum.js";

export async function render(main, ctx) {
  const { raiz, corpo } = tela("Sucessão e decisões");
  main.appendChild(raiz);
  const area = h("div");
  corpo.appendChild(area);
  const aoFim = () => ctx.ir("sucessao");
  const supremo = !!ctx.membro?.lider_supremo;
  const veDecisoes = ctx.pode("sucessao_gerenciar", "relatorios_ver");
  comEstados(area, async () => {
    const [suc, decisoes, membros] = await Promise.all([
      api.ler("sucessao", { select: "*", ordem: [["desde", false]], limite: 10 }),
      veDecisoes ? api.ler("decisoes_lideranca", { select: "*", ordem: [["criado_em", false]], limite: 40 }) : [],
      membrosAtivos(),
    ]);
    return { suc, decisoes, membros };
  }, ({ suc, decisoes, membros }) => {
    const nick = mapaNicks(membros);
    const atual = suc.find((s) => s.ativo);
    area.appendChild(h("section", { class: "secao" }, h("h2", null, "Segundo em comando"),
      atual ? h("div", { class: "bloco bloco-acao" }, h("p", { class: "carteirinha-nick" }, nick(atual.membro_id)), h("p", { class: "fraco" }, `Desde ${dataLonga(atual.desde)}${atual.motivo ? ` · ${atual.motivo}` : ""}`))
        : vazio("Ninguém definido", "Se o líder sumir, o clã não sabe quem assume. Vale definir."),
      supremo ? formSegundo(membros.filter((m) => !m.lider_supremo && !m.alt_de && m.status === "ativo"), aoFim) : h("p", { class: "fraco pequeno" }, "Só o líder supremo define o segundo em comando."),
      suc.filter((s) => !s.ativo).length ? h("details", { class: "recolher" }, h("summary", null, "Histórico"), h("div", null, h("ul", { class: "lista" }, suc.filter((s) => !s.ativo).map((s) => h("li", null, h("div", { class: "linha" }, h("span", { class: "linha-titulo" }, nick(s.membro_id)), h("span", { class: "linha-lado fraco pequeno" }, `${dataLonga(s.desde)} – ${dataLonga(s.ate)}`))))))) : null));
    if (veDecisoes) area.appendChild(h("section", { class: "secao" }, h("h2", null, "Decisões da liderança"),
      ctx.pode("sucessao_gerenciar") ? formDecisao(aoFim) : null,
      decisoes.length ? h("ul", { class: "lista" }, decisoes.map((d) => h("li", null, h("article", { class: "secao pedido" },
        h("div", { class: "secao-titulo" }, h("h3", null, d.titulo), d.status === "anulada" ? h("span", { class: "selo selo-neutro" }, "Anulada") : null),
        h("p", { class: "quebra" }, d.texto),
        h("p", { class: "fraco pequeno" }, `${nick(d.registrado_por)} · ${dataHora(d.criado_em)}${d.corrige_id ? " · corrige uma decisão anterior" : ""}${d.motivo_anulacao ? ` · anulada: ${d.motivo_anulacao}` : ""}`),
        d.status !== "anulada" && ctx.pode("sucessao_gerenciar") ? botaoComMotivo({ rotulo: "Anular", titulo: "Anular decisão?", rpc: "anular_decisao", args: { p_decisao: d.id }, ok: "Decisão anulada.", aoFim }) : null)))) : vazio("Nenhuma decisão registrada", null)));
  });
}

function formSegundo(candidatos, aoFim) {
  const quem = selecao(candidatos.map((m) => [m.id, m.nick]), "", { name: "segundo" });
  const motivo = h("input", { type: "text", name: "motivo", maxlength: "300", autocomplete: "off" });
  const salvar = h("button", { type: "submit", class: "botao botao-cheio" }, "Definir segundo em comando");
  if (!candidatos.length) return h("p", { class: "fraco" }, "Nenhum membro ativo (sem ser alt) para escolher.");
  return h("details", { class: "recolher" }, h("summary", null, "Trocar segundo em comando"), h("div", null, h("form", { class: "form", novalidate: true, onsubmit: async (ev) => {
    ev.preventDefault();
    const nome = quem.options[quem.selectedIndex]?.textContent;
    if (!(await confirmar({ titulo: `${nome} como segundo em comando?`, texto: "O anterior sai e fica no histórico.", sim: "Definir" }))) return;
    await ocupado(salvar, async () => {
      try { await api.rpc("definir_segundo_comando", { p_membro: quem.value, p_motivo: motivo.value.trim() || null }); avisar("Segundo em comando definido."); aoFim(); }
      catch (e) { falhou(e); }
    });
  } }, campo("Membro", quem), campo("Motivo (opcional)", motivo), salvar)));
}

function formDecisao(aoFim) {
  const titulo = h("input", { type: "text", name: "titulo", maxlength: "100", autocomplete: "off" });
  const texto = h("textarea", { name: "texto", maxlength: "3000", rows: "4", autocomplete: "off" });
  const salvar = h("button", { type: "submit", class: "botao botao-cheio" }, "Registrar decisão");
  return h("details", { class: "recolher" }, h("summary", null, "Registrar decisão"), h("div", null, h("form", { class: "form", novalidate: true, onsubmit: async (ev) => {
    ev.preventDefault();
    [titulo, texto].forEach((i) => marcarErro(i, null));
    if (!titulo.value.trim()) { marcarErro(titulo, "Digita o título."); titulo.focus(); return; }
    if (!texto.value.trim()) { marcarErro(texto, "Escreve a decisão."); texto.focus(); return; }
    await ocupado(salvar, async () => {
      try { await api.rpc("registrar_decisao", { p_titulo: titulo.value.trim(), p_texto: texto.value.trim(), p_corrige: null }); avisar("Decisão registrada."); aoFim(); }
      catch (e) { falhou(e); }
    });
  } }, campo("Título", titulo), campo("Decisão", texto), salvar)));
}
