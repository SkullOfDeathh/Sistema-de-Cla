// Aprovar entregas (farm_aprovar_entregas): pendentes primeiro; aprovar em 1 toque, recusar com motivo.
import * as api from "../api.js";
import { h, tela, comEstados, vazio, dataHora, relativo, ocupado, avisar, falhou, pedirTexto, mensagemErro, seloStatus } from "../ui.js";
import { recursosAtivos, itensTexto } from "./_comum.js";

export async function render(main, ctx) {
  const { raiz, corpo } = tela("Aprovar entregas", "A entrega só conta para a meta depois da sua aprovação.");
  main.appendChild(raiz);
  const area = h("div");
  corpo.appendChild(area);
  comEstados(area, async () => {
    const [pendentes, recursos, membros] = await Promise.all([
      api.ler("entregas", { select: "*", filtros: [["status", "eq", "pendente"]], ordem: [["criado_em", true]], limite: 100 }),
      recursosAtivos().catch(() => []),
      api.ler("membros_publico", { select: "id, nick" }).catch(() => []),
    ]);
    const nicks = new Map(membros.map((m) => [m.id, m.nick]));
    return { pendentes, recursos, nicks };
  }, ({ pendentes, recursos, nicks }) => {
    if (!pendentes.length) { area.appendChild(vazio("Nenhuma entrega esperando", "Quando alguém registrar, aparece aqui.")); return; }
    area.appendChild(h("p", { class: "fraco pequeno", "aria-live": "polite", id: "contagem-entregas" }, `${pendentes.length} pendente${pendentes.length === 1 ? "" : "s"}`));
    const lista = h("ul", { class: "lista" });
    for (const e of pendentes) lista.appendChild(h("li", null, cartao(e, recursos, nicks.get(e.membro_id) || e.nick || "Membro", ctx)));
    area.appendChild(lista);
  });
}

function cartao(e, recursos, nick, ctx) {
  const img = h("div");
  const eu = e.membro_id === ctx.membro?.id;
  const art = h("article", { class: "secao pedido", "aria-label": `Entrega de ${nick}` },
    h("div", { class: "secao-titulo" }, h("h3", { class: "quebra", translate: "no" }, nick), h("small", null, relativo(e.criado_em))),
    h("p", { class: "numero" }, h("strong", null, itensTexto(e.itens, recursos))),
    h("p", { class: "fraco pequeno" }, `Enviada ${dataHora(e.criado_em)}`, e.corrige_id ? " · é correção de outra entrega" : ""),
    e.print_repetido ? h("p", { class: "bloco bloco-alerta" }, "Esse print já foi usado em outra entrega. Confere antes de aprovar.") : null,
    e.print_path ? h("button", { type: "button", class: "botao-link", onclick: async (ev) => {
      ev.currentTarget.remove();
      try { img.appendChild(h("img", { class: "previa-print", src: await api.urlPrint(e.print_path), alt: `Print da entrega de ${nick}`, width: "360", height: "260", loading: "lazy" })); }
      catch (err) { img.appendChild(h("p", { class: "erro-campo" }, mensagemErro(err))); }
    } }, "Ver print") : h("p", { class: "fraco pequeno" }, "Sem print."),
    img,
    eu ? h("p", { class: "fraco" }, "Essa entrega é sua: outro oficial decide.") : h("div", { class: "acoes" },
      h("button", { type: "button", class: "botao botao-fantasma", onclick: (ev) => decidir(ev.currentTarget, false) }, "Recusar"),
      h("button", { type: "button", class: "botao botao-ok", onclick: (ev) => decidir(ev.currentTarget, true) }, "Aprovar")));

  async function decidir(botao, aprovar) {
    let motivo = null;
    if (!aprovar) {
      motivo = await pedirTexto({ titulo: `Recusar entrega de ${nick}?`, texto: "A pessoa vê o motivo e pode corrigir.", rotulo: "Motivo", sim: "Recusar entrega" });
      if (!motivo) return;
    }
    await ocupado(botao, async () => {
      try {
        await api.rpc("decidir_entrega", { p_entrega: e.id, p_aprovar: aprovar, p_motivo: motivo });
        art.replaceChildren(h("div", { class: "linha" }, h("div", { class: "linha-principal" }, h("div", { class: "linha-titulo" }, nick), h("div", { class: "linha-sub" }, itensTexto(e.itens, recursos))), seloStatus(aprovar ? "aprovado" : "recusado")));
        avisar(aprovar ? `Entrega de ${nick} aprovada.` : `Entrega de ${nick} recusada.`);
        ctx.atualizarContadores();
      } catch (err) { falhou(err); }
    }, aprovar ? "Aprovando…" : "Recusando…");
  }
  return art;
}
