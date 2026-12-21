// Recrutamento (recrutamento_gerenciar): vagas e candidaturas. A página pública é #recrutar.
import * as api from "../api.js";
import { h, tela, comEstados, vazio, campo, ocupado, avisar, falhou, marcarErro, relativo, botaoCopiar } from "../ui.js";
import { botaoComMotivo, botaoAcao } from "./_comum.js";

const ST = { nova: ["Nova", "selo-alerta"], em_analise: ["Em análise", "selo-alerta"], aceita: ["Aceita", "selo-ok"], recusada: ["Recusada", "selo-perigo"], arquivada: ["Arquivada", "selo-neutro"] };

export async function render(main, ctx) {
  const { raiz, corpo } = tela("Recrutamento");
  main.appendChild(raiz);
  const link = `${location.origin}${location.pathname}#recrutar`;
  corpo.appendChild(h("div", { class: "bloco" }, h("p", null, "Página pública de vagas (sem login):"), h("p", { class: "texto-pronto", translate: "no" }, link), botaoCopiar(link, "Copiar link", "Link copiado.")));
  const area = h("div");
  corpo.appendChild(area);
  const aoFim = () => ctx.ir("recrutamento");
  comEstados(area, async () => {
    const [vagas, cands] = await Promise.all([
      api.ler("vagas", { select: "*", ordem: [["criada_em", false]] }),
      api.ler("candidaturas", { select: "*", ordem: [["criado_em", false]], limite: 60 }),
    ]);
    return { vagas, cands };
  }, ({ vagas, cands }) => {
    const titulo = (id) => vagas.find((v) => v.id === id)?.titulo || "Sem vaga específica";
    const abertas = cands.filter((c) => ["nova", "em_analise"].includes(c.status));
    area.appendChild(h("section", { class: "secao" }, h("h2", null, `Candidaturas abertas (${abertas.length})`),
      abertas.length ? h("ul", { class: "lista" }, abertas.map((c) => h("li", null, h("article", { class: "secao pedido" },
        h("div", { class: "secao-titulo" }, h("h3", { translate: "no" }, c.nick), h("span", { class: `selo ${ST[c.status][1]}` }, ST[c.status][0])),
        h("p", { class: "fraco pequeno" }, `ID ${c.id_oxide} · ${titulo(c.vaga_id)} · ${relativo(c.criado_em)}`),
        c.mensagem ? h("p", { class: "quebra" }, c.mensagem) : null,
        c.contato ? h("p", { class: "quebra" }, h("strong", null, "Contato: "), c.contato) : null,
        h("p", { class: "fraco pequeno" }, "Antes de aceitar, consulta o ID na blacklist. Para entrar no clã, gera um código de entrada."),
        h("div", { class: "acoes" },
          c.status === "nova" ? botaoAcao({ rotulo: "Em análise", rpc: "decidir_candidatura", args: { p_candidatura: c.id, p_status: "em_analise", p_motivo: null }, ok: "Marcada em análise.", aoFim }) : null,
          botaoAcao({ rotulo: "Aceitar", rpc: "decidir_candidatura", args: { p_candidatura: c.id, p_status: "aceita", p_motivo: null }, ok: "Aceita. Gera um código de entrada para a pessoa.", classe: "botao botao-ok botao-pequeno", aoFim, confirmarTexto: "Depois gera um código de entrada e manda para a pessoa." }),
          botaoComMotivo({ rotulo: "Recusar", titulo: `Recusar ${c.nick}?`, rpc: "decidir_candidatura", args: { p_candidatura: c.id, p_status: "recusada" }, ok: "Recusada.", aoFim }),
          ctx.pode("blacklist_consultar") ? h("a", { class: "botao botao-fantasma botao-pequeno", href: `#blacklist/${encodeURIComponent(c.id_oxide)}` }, "Ver blacklist") : null))))) : vazio("Nenhuma candidatura aberta", "Divulga o link da página pública.")));
    const antigas = cands.filter((c) => !["nova", "em_analise"].includes(c.status));
    if (antigas.length) area.appendChild(h("details", { class: "recolher" }, h("summary", null, `Decididas (${antigas.length})`), h("div", null, h("ul", { class: "lista" }, antigas.map((c) => h("li", null, h("div", { class: "linha" },
      h("div", { class: "linha-principal" }, h("div", { class: "linha-titulo" }, c.nick), h("div", { class: "linha-sub" }, `${titulo(c.vaga_id)}${c.motivo ? ` · ${c.motivo}` : ""}`)),
      h("span", { class: `selo ${(ST[c.status] || [])[1]}` }, (ST[c.status] || [c.status])[0]))))))));
    area.appendChild(h("section", { class: "secao" }, h("h2", null, "Vagas"),
      vagas.length ? h("ul", { class: "lista" }, vagas.map((v) => h("li", null, h("div", { class: "linha" },
        h("div", { class: "linha-principal" }, h("div", { class: "linha-titulo" }, v.titulo), h("div", { class: "linha-sub" }, v.aberta ? `Aberta ${relativo(v.criada_em)}` : "Fechada")),
        v.aberta ? botaoAcao({ rotulo: "Fechar", rpc: "fechar_vaga", args: { p_vaga: v.id, p_motivo: null }, ok: "Vaga fechada.", aoFim, confirmarTexto: "Some da página pública." }) : h("span", { class: "selo selo-neutro" }, "Fechada"))))) : vazio("Nenhuma vaga", "Cria uma vaga para aparecer na página pública."),
      formVaga(aoFim)));
  });
}

function formVaga(aoFim) {
  const titulo = h("input", { type: "text", name: "titulo", maxlength: "80", autocomplete: "off", placeholder: "Ex.: Farmer de madeira…" });
  const desc = h("textarea", { name: "descricao", maxlength: "1000", rows: "3", autocomplete: "off" });
  const req = h("input", { type: "text", name: "requisitos", maxlength: "500", autocomplete: "off", placeholder: "Ex.: online à noite…" });
  const salvar = h("button", { type: "submit", class: "botao botao-cheio" }, "Abrir vaga");
  return h("details", { class: "recolher" }, h("summary", null, "Abrir vaga"), h("div", null, h("form", { class: "form", novalidate: true, onsubmit: async (ev) => {
    ev.preventDefault();
    marcarErro(titulo, null);
    if (!titulo.value.trim()) { marcarErro(titulo, "Digita o título."); titulo.focus(); return; }
    await ocupado(salvar, async () => {
      try { await api.rpc("criar_vaga", { p_titulo: titulo.value.trim(), p_descricao: desc.value.trim() || null, p_requisitos: req.value.trim() || null }); avisar("Vaga aberta."); aoFim(); }
      catch (e) { falhou(e); }
    });
  } }, campo("Título", titulo), campo("Descrição", desc), campo("Requisitos", req), salvar)));
}
