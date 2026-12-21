// Fila do líder: pedidos de entrada (validação no Oxide + blacklist antes de aprovar) e demais pendências (fila_lider).
import * as api from "../api.js";
import { h, juntar, tela, comEstados, vazio, seloStatus, dataHora, relativo, ocupado, confirmar, pedirTexto, avisar, falhou, mensagemErro, selecao, limpar, icone, campo, num } from "../ui.js";

const VALIDACAO = {
  pendente: ["Não validado", "selo-neutro", "Toca em Validar no Oxide."],
  valido: ["ID válido", "selo-ok", "O ID existe no Oxide."],
  invalido: ["ID não existe", "selo-perigo", "ID não existe no Oxide. Recusa ou pede para mandar de novo."],
  sem_cota: ["Sem cota hoje", "selo-alerta", "Cota do dia acabou. Tenta amanhã."],
  erro: ["Falhou", "selo-alerta", "Não deu para validar agora. Tenta de novo."],
};

export async function render(main, ctx) {
  const { raiz, corpo } = tela("Liderança", "Tudo que espera sua decisão, num lugar só.");
  main.appendChild(raiz);
  const areaPedidos = h("div");
  const areaOutros = h("div");
  if (ctx.pode("aprovacoes_membros")) corpo.append(h("section", { class: "secao", "aria-labelledby": "t-pedidos" }, h("h2", { id: "t-pedidos" }, "Pedidos de entrada"), areaPedidos));
  corpo.append(h("section", { class: "secao", "aria-labelledby": "t-outros" }, h("h2", { id: "t-outros" }, "Outras pendências"), areaOutros));

  if (ctx.pode("aprovacoes_membros")) {
    const carregar = async () => {
      const [pedidos, patentes] = await Promise.all([
        api.ler("pedidos_promocao_lideranca", { select: "id, user_id, id_oxide, nick, print_path, ocr_nick, ocr_id, ocr_confianca, validacao, validado_em, blacklist, criado_em", filtros: [["status", "eq", "aberto"]], ordem: [["criado_em", true]] }),
        api.ler("patentes", { select: "id, nome, ordem, lider_supremo, ativa", filtros: [["ativa", "eq", true]], ordem: [["ordem", true]] }),
      ]);
      return { pedidos, patentes: patentes.filter((p) => !p.lider_supremo) };
    };
    comEstados(areaPedidos, carregar, ({ pedidos, patentes }) => {
      if (!pedidos.length) { areaPedidos.appendChild(vazio("Nenhum pedido de entrada", "Quando alguém usar um código, o pedido aparece aqui.", h("a", { class: "botao botao-fantasma botao-pequeno", href: "#codigos" }, "Gerar código"))); return; }
      const lista = h("ul", { class: "lista" });
      for (const p of pedidos) lista.appendChild(h("li", null, cartaoPedido(p, patentes, ctx)));
      areaPedidos.appendChild(lista);
    });
  }

  comEstados(areaOutros, () => carregarFila(), (fila) => {
    const outros = (fila || []).filter((f) => (f.tipo || f.area) !== "promocao");
    if (!outros.length) { areaOutros.appendChild(vazio("Nada pendente", "Entregas, cofre e loot esperando decisão aparecem aqui.")); return; }
    // filtros por tipo (só aparência: a lista é a mesma de fila_lider)
    const tipos = new Map();
    for (const f of outros) { const t = f.tipo || f.area || "outro"; tipos.set(t, (tipos.get(t) || 0) + 1); }
    const lista = h("ul", { class: "lista fila-lista" });
    const itens = outros.map((f) => { const li = h("li", { dataset: { tipo: f.tipo || f.area || "outro" } }, itemFila(f, ctx)); lista.appendChild(li); return li; });
    if (tipos.size > 1) {
      const chips = h("div", { class: "chips", role: "group", "aria-label": "Filtrar pendências" });
      const marcar = (alvo, tipo) => {
        chips.querySelectorAll("button").forEach((b) => b.setAttribute("aria-pressed", String(b === alvo)));
        itens.forEach((li) => { li.hidden = tipo !== null && li.dataset.tipo !== tipo; });
      };
      const todos = h("button", { type: "button", class: "chip", "aria-pressed": "true", onclick: (ev) => marcar(ev.currentTarget, null) }, "Tudo ", h("span", { class: "chip-n" }, String(outros.length)));
      chips.appendChild(todos);
      for (const [t, n] of tipos) chips.appendChild(h("button", { type: "button", class: "chip", "aria-pressed": "false", onclick: (ev) => marcar(ev.currentTarget, t) }, `${ROTULO_TIPO[t] || t} `, h("span", { class: "chip-n" }, String(n))));
      areaOutros.appendChild(chips);
    }
    areaOutros.appendChild(lista);
  });
}

/** fila_lider() (farm + módulos). Enquanto o farm não existir no servidor, usa pendencias_modulos() (0029). */
export async function carregarFila() {
  try {
    const f = (await api.rpc("fila_lider")) || [];
    f.completa = true; // já inclui area 'promocao'
    return f;
  } catch (e) {
    if (!/ainda não está ligada/.test(mensagemErro(e))) throw e;
    return (await api.rpc("pendencias_modulos")) || [];
  }
}

// Decisão rápida na própria fila: area → RPC (docs/PLANO.md, "Fila do líder").
const DECISAO = {
  entrega: { rpc: "decidir_entrega", id: "p_entrega", aprovar: (v) => ({ p_aprovar: v }) },
  cofre_movimento: { rpc: "decidir_movimento_cofre", id: "p_mov", aprovar: (v) => ({ p_aprovar: v }) },
  loot: { rpc: "decidir_loot", id: "p_raid", aprovar: (v) => ({ p_aprovar: v }) },
  upkeep: { rpc: "decidir_upkeep", id: "p_contribuicao", aprovar: (v) => ({ p_aprovar: v }) },
  pedido_craft: { rpc: "atualizar_craft", id: "p_pedido", aprovar: (v) => ({ p_status: v ? "aceito" : "recusado" }), motivoCampo: "p_obs" },
};

const DESTINO = { entrega: "aprovar-entregas", cofre: "cofre", cofre_movimento: "cofre", pedido_craft: "cofre", loot: "loot", upkeep: "upkeep", candidatura: "recrutamento", ausencia: "status", risco: "status" };
const ROTULO_TIPO = { entrega: "Entrega", cofre: "Cofre", cofre_movimento: "Cofre", pedido_craft: "Pedido de craft", loot: "Loot", upkeep: "Upkeep", candidatura: "Candidatura", ausencia: "Ausência", risco: "Risco" };

function itemFila(f, ctx) {
  const tipo = f.tipo || f.area || "outro";
  const rota = DESTINO[tipo] || "fila";
  const titulo = f.titulo || f.resumo || f.descricao || ROTULO_TIPO[tipo] || "Pendência";
  const quem = f.nick || f.membro_nick || f.quem || "";
  const d = DECISAO[tipo];
  const caixa = h("div", { class: "linha fila-item" });
  const decidir = async (botao, aprovar) => {
    let motivo = null;
    if (!aprovar) {
      motivo = await pedirTexto({ titulo: `Recusar: ${titulo}?`, texto: "Quem lançou vê o motivo.", rotulo: "Motivo", sim: "Recusar" });
      if (!motivo) return;
    }
    await ocupado(botao, async () => {
      try {
        await api.rpc(d.rpc, { [d.id]: f.ref_id, ...d.aprovar(aprovar), [d.motivoCampo || "p_motivo"]: motivo });
        caixa.replaceChildren(h("div", { class: "linha-principal" }, h("div", { class: "linha-titulo" }, titulo), h("div", { class: "linha-sub" }, quem)), seloStatus(aprovar ? "aprovado" : "recusado"));
        avisar(aprovar ? "Aprovado." : "Recusado.");
        ctx.atualizarContadores();
      } catch (e) { falhou(e); }
    }, "…");
  };
  juntar(caixa,
    h("div", { class: "linha-principal" },
      h("div", { class: "linha-titulo" }, titulo),
      h("div", { class: "linha-sub" }, [ROTULO_TIPO[tipo] || tipo, quem, f.criado_em ? relativo(f.criado_em) : null].filter(Boolean).join(" · ")),
      f.detalhe ? h("div", { class: "linha-sub" }, f.detalhe) : null),
    h("div", { class: "linha-lado acoes" },
      d ? [
        h("button", { type: "button", class: "botao botao-ok botao-pequeno", onclick: (ev) => decidir(ev.currentTarget, true) }, tipo === "pedido_craft" ? "Aceitar" : "Aprovar"),
        h("button", { type: "button", class: "botao botao-fantasma botao-pequeno", onclick: (ev) => decidir(ev.currentTarget, false) }, "Recusar"),
      ] : null,
      h("a", { class: "botao botao-fantasma botao-pequeno", href: `#${rota}` }, d ? "Detalhes" : "Abrir")));
  return caixa;
}

function resumoBlacklist(bl) {
  if (!bl) return h("p", { class: "fraco" }, "Blacklist ainda não consultada.");
  const total = Number(bl.total) || 0;
  if (!total) return h("p", null, h("span", { class: "selo selo-ok" }, "Limpo"), " Nenhuma ocorrência na blacklist central.");
  const confirmadas = Number(bl.confirmadas) || 0;
  const relatadas = Number(bl.relatadas) || 0;
  const clas = Number(bl.clas_distintos) || 0;
  return h("div", { class: "bloco bloco-alerta" },
    h("p", null, h("strong", null, `${num(total)} ocorrência${total > 1 ? "s" : ""} na blacklist`)),
    h("p", null, `${num(confirmadas)} confirmada${confirmadas === 1 ? "" : "s"} pelo moderador · ${num(relatadas)} relatada${relatadas === 1 ? "" : "s"}`),
    h("p", null, `Relatado por ${num(clas)} clã${clas === 1 ? "" : "s"} diferente${clas === 1 ? "" : "s"}.`),
    bl.expiradas ? h("p", { class: "fraco" }, `${num(bl.expiradas)} expirada(s).`) : null,
    h("a", { class: "botao botao-fantasma botao-pequeno", href: "#blacklist" }, "Ver detalhes na blacklist"));
}

function cartaoPedido(p, patentes, ctx) {
  const caixa = h("article", { class: "secao", style: null, "aria-label": `Pedido de ${p.nick}` });
  caixa.classList.add("pedido");
  const desenhar = () => {
    limpar(caixa);
    const [rot, cls, ajuda] = VALIDACAO[p.validacao] || VALIDACAO.pendente;
    const divergeId = p.ocr_id && p.ocr_id !== p.id_oxide;
    const divergeNick = p.ocr_nick && p.ocr_nick.trim().toLowerCase() !== p.nick.trim().toLowerCase();
    const bl = p.blacklist;
    const podeAprovar = p.validacao === "valido" && !!bl;
    const patente = selecao(patentes.map((x) => [x.id, x.nome]), patentes.length ? patentes[patentes.length - 1].id : "", { name: "patente" });
    const imgArea = h("div");
    juntar(caixa,
      h("div", { class: "secao-titulo" }, h("h3", { class: "quebra" }, p.nick), h("small", null, relativo(p.criado_em))),
      h("dl", { class: "carteirinha-campos" },
        h("div", null, h("dt", null, "ID no Oxide"), h("dd", { class: "numero" }, p.id_oxide)),
        h("div", null, h("dt", null, "Validação"), h("dd", null, h("span", { class: `selo ${cls}` }, rot))),
        h("div", null, h("dt", null, "Lido do print"), h("dd", null, p.ocr_id || p.ocr_nick ? `${p.ocr_nick || "—"} / ${p.ocr_id || "—"}` : "Digitado à mão")),
        h("div", null, h("dt", null, "Enviado"), h("dd", null, dataHora(p.criado_em)))),
      divergeId || divergeNick ? h("p", { class: "bloco bloco-alerta" }, `O print não bate com o digitado (${[divergeNick ? "nick" : null, divergeId ? "ID" : null].filter(Boolean).join(" e ")}). Confere no print antes de aprovar.`) : null,
      p.print_path ? h("button", { type: "button", class: "botao-link", onclick: async (ev) => {
        ev.currentTarget.remove();
        try {
          const url = await api.urlPrint(p.print_path);
          imgArea.appendChild(h("img", { class: "previa-print", src: url, alt: `Print do perfil de ${p.nick}`, width: "360", height: "260", loading: "lazy" }));
        } catch (e) { imgArea.appendChild(h("p", { class: "erro-campo" }, mensagemErro(e))); }
      } }, "Ver print do perfil") : h("p", { class: "fraco" }, "Sem print."),
      imgArea,
      h("p", { class: "fraco pequeno" }, ajuda),
      resumoBlacklist(bl),
      h("button", { type: "button", class: "botao botao-fantasma botao-cheio", onclick: (ev) => validar(ev.currentTarget) }, icone("defesa"), p.validacao === "pendente" ? "Validar no Oxide" : "Validar de novo"),
      campo("Entra com a patente", patente),
      h("div", { class: "acoes" },
        h("button", { type: "button", class: "botao botao-fantasma", onclick: (ev) => recusar(ev.currentTarget) }, "Recusar"),
        h("button", { type: "button", class: "botao botao-ok", disabled: !podeAprovar, "aria-describedby": podeAprovar ? null : `por-que-${p.id}`, onclick: (ev) => aprovar(ev.currentTarget, patente.value) }, "Aprovar entrada")),
      podeAprovar ? null : h("p", { class: "fraco pequeno", id: `por-que-${p.id}` }, "Aprovar só libera com ID válido e blacklist consultada."),
    );
  };

  async function validar(botao) {
    await ocupado(botao, async () => {
      try {
        const r = await api.funcao("promocao-validar", { pedido_id: p.id });
        p.validacao = r?.validacao || p.validacao;
        p.blacklist = r?.blacklist ?? p.blacklist;
        const [rot] = VALIDACAO[p.validacao] || VALIDACAO.pendente;
        avisar(`${p.nick}: ${rot}.`, p.validacao === "valido" ? "ok" : "erro");
        desenhar();
      } catch (e) { falhou(e); }
    }, "Validando…");
  }
  async function aprovar(botao, patenteId) {
    const total = Number(p.blacklist?.total) || 0;
    const ok = await confirmar({
      titulo: `Aprovar ${p.nick}?`,
      texto: total ? `Atenção: ${total} ocorrência(s) na blacklist. Aprovar mesmo assim?` : "Vira membro em teste com a patente escolhida.",
      sim: "Aprovar entrada",
    });
    if (!ok) return;
    await ocupado(botao, async () => {
      try {
        await api.rpc("decidir_promocao", { p_pedido: p.id, p_aprovar: true, p_patente: patenteId || null, p_motivo: null });
        avisar(`${p.nick} agora é membro em teste.`);
        caixa.closest("li")?.remove();
        ctx.atualizarContadores();
      } catch (e) { falhou(e); }
    }, "Aprovando…");
  }
  async function recusar(botao) {
    const motivo = await pedirTexto({ titulo: `Recusar ${p.nick}?`, texto: "A pessoa vê o motivo e pode pedir de novo com outro código.", rotulo: "Motivo", sim: "Recusar pedido" });
    if (!motivo) return;
    await ocupado(botao, async () => {
      try {
        await api.rpc("decidir_promocao", { p_pedido: p.id, p_aprovar: false, p_patente: null, p_motivo: motivo });
        avisar("Pedido recusado.");
        caixa.closest("li")?.remove();
        ctx.atualizarContadores();
      } catch (e) { falhou(e); }
    }, "Recusando…");
  }
  desenhar();
  return caixa;
}
