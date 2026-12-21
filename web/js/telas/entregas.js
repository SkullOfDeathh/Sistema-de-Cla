// Minhas entregas: histórico com status. Correção = entrega nova (abre #registrar/<id>).
import * as api from "../api.js";
import { h, tela, comEstados, vazio, seloStatus, dataHora } from "../ui.js";
import { recursosAtivos, itensTexto } from "./_comum.js";

export async function render(main, ctx) {
  const { raiz, corpo } = tela("Minhas entregas", "Só conta o que foi aprovado.");
  main.appendChild(raiz);
  const area = h("div");
  corpo.append(h("a", { class: "botao botao-cheio", href: "#registrar" }, "Registrar entrega"), area);
  comEstados(area, async () => {
    const [entregas, recursos] = await Promise.all([
      api.ler("entregas", { select: "*", filtros: [["membro_id", "eq", ctx.membro.id]], ordem: [["criado_em", false]], limite: 60 }),
      recursosAtivos().catch(() => []),
    ]);
    return { entregas, recursos };
  }, ({ entregas, recursos }) => {
    if (!entregas.length) { area.appendChild(vazio("Nenhuma entrega ainda", "Sua primeira entrega aparece aqui com o status.")); return; }
    area.appendChild(h("ul", { class: "lista" }, entregas.map((e) => h("li", null,
      h("div", { class: "linha" },
        h("div", { class: "linha-principal" },
          h("div", { class: "linha-titulo numero" }, itensTexto(e.itens, recursos) || "—"),
          h("div", { class: "linha-sub" }, dataHora(e.criado_em), e.corrige_id ? " · correção" : ""),
          e.status === "recusado" && e.motivo ? h("div", { class: "linha-sub" }, `Motivo: ${e.motivo}`) : null,
          e.status === "aprovado" ? h("div", { class: "linha-sub" }, "Aprovada. Para corrigir, chama um oficial.") : null,
          e.status === "anulado" ? h("div", { class: "linha-sub" }, "Substituída por uma correção.") : null,
          e.print_repetido ? h("div", { class: "linha-sub" }, h("span", { class: "selo selo-alerta" }, "Print repetido")) : null),
        h("div", { class: "linha-lado acoes" },
          seloStatus(e.status),
          e.status === "pendente" || e.status === "recusado" ? h("a", { class: "botao botao-fantasma botao-pequeno", href: `#registrar/${e.id}` }, "Corrigir") : null))))));
  });
}
