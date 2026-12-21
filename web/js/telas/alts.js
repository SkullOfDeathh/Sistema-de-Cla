// Contas alt: conta secundária ligada à ficha principal (membros_gerenciar).
import * as api from "../api.js";
import { h, tela, comEstados, vazio, campo, ocupado, avisar, falhou, selecao } from "../ui.js";
import { botaoComMotivo, membrosAtivos, mapaNicks } from "./_comum.js";

export async function render(main, ctx) {
  const { raiz, corpo } = tela("Contas alt", "Liga a conta secundária à principal. Uma alt não tem alt.");
  main.appendChild(raiz);
  const area = h("div");
  corpo.appendChild(area);
  const aoFim = () => ctx.ir("alts");
  comEstados(area, () => membrosAtivos(), (membros) => {
    const nick = mapaNicks(membros);
    const alts = membros.filter((m) => m.alt_de);
    const principais = membros.filter((m) => !m.alt_de);
    const livres = membros.filter((m) => !m.alt_de && !m.lider_supremo && !membros.some((x) => x.alt_de === m.id));
    area.appendChild(h("section", { class: "secao" }, h("h2", null, "Alts ligadas"),
      alts.length ? h("ul", { class: "lista" }, alts.map((a) => h("li", null, h("div", { class: "linha" },
        h("div", { class: "linha-principal" }, h("div", { class: "linha-titulo", translate: "no" }, a.nick), h("div", { class: "linha-sub" }, `alt de ${nick(a.alt_de)}`)),
        botaoComMotivo({ rotulo: "Desligar", titulo: `Desligar ${a.nick} da principal?`, rpc: "desvincular_alt", args: { p_alt: a.id }, ok: "Alt desligada.", aoFim }))))) : vazio("Nenhuma alt ligada", null)));
    if (livres.length < 1 || principais.length < 2) return;
    const alt = selecao(livres.map((m) => [m.id, m.nick]), "", { name: "alt" });
    const pri = selecao(principais.filter((m) => !m.lider_supremo || true).map((m) => [m.id, m.nick]), "", { name: "principal" });
    const salvar = h("button", { type: "submit", class: "botao botao-cheio" }, "Ligar alt");
    area.appendChild(h("form", { class: "form bloco", novalidate: true, onsubmit: async (ev) => {
      ev.preventDefault();
      if (alt.value === pri.value) { avisar("Escolhe contas diferentes.", "erro"); return; }
      await ocupado(salvar, async () => {
        try { await api.rpc("vincular_alt", { p_alt: alt.value, p_principal: pri.value }); avisar("Alt ligada."); aoFim(); }
        catch (e) { falhou(e); }
      });
    } }, h("h2", null, "Ligar alt"), campo("Conta alt", alt), campo("Conta principal", pri), salvar));
  });
}
