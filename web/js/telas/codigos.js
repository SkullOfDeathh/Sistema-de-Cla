// Códigos de entrada: gerar (uso único, 48h), listar, copiar.
import * as api from "../api.js";
import { h, tela, comEstados, vazio, ocupado, falhou, botaoCopiar, dataHora, limpar } from "../ui.js";

function situacao(c) {
  if (c.cancelado) return ["Cancelado", "selo-neutro"];
  if (c.usado_por) return ["Usado", "selo-ok"];
  if (new Date(c.expira_em) < new Date()) return ["Vencido", "selo-neutro"];
  return ["Válido", "selo-alerta"];
}

export async function render(main, ctx) {
  const { raiz, corpo } = tela("Códigos de entrada", "Cada código vale 48 horas e só para uma pessoa.");
  main.appendChild(raiz);
  const novo = h("div", { "aria-live": "polite" });
  const gerar = h("button", { type: "button", class: "botao botao-cheio" }, "Gerar código novo");
  const area = h("div");
  const textoConvite = (cod) => `Código de entrada do ${ctx.cla.nome}: ${cod}\nVale 48h e só uma vez.\nEntra em ${location.origin}${location.pathname}, cria a conta e toca em "Tenho um código".`;

  gerar.addEventListener("click", () => ocupado(gerar, async () => {
    try {
      const cod = await api.rpc("gerar_codigo_entrada");
      limpar(novo).appendChild(h("div", { class: "bloco bloco-acao" },
        h("p", { class: "codigo-grande numero", translate: "no" }, cod),
        h("p", { class: "texto-pronto" }, textoConvite(cod)),
        h("div", { class: "acoes" }, botaoCopiar(cod, "Copiar código", "Código copiado."), botaoCopiar(() => textoConvite(cod), "Copiar convite", "Convite copiado. Cola no jogo ou no grupo."))));
      carregar();
    } catch (e) { falhou(e); }
  }, "Gerando…"));

  corpo.append(gerar, novo, h("section", { class: "secao" }, h("h2", null, "Últimos códigos"), area));
  const carregar = () => comEstados(area,
    () => api.ler("codigos_entrada", { select: "id, codigo, criado_em, expira_em, usado_por, usado_em, cancelado", ordem: [["criado_em", false]], limite: 30 }),
    (lista) => {
      if (!lista.length) { area.appendChild(vazio("Nenhum código ainda", "Gera um e manda para quem vai entrar.")); return; }
      area.appendChild(h("ul", { class: "lista" }, lista.map((c) => {
        const [rot, cls] = situacao(c);
        const valido = rot === "Válido";
        return h("li", null, h("div", { class: "linha" },
          h("div", { class: "linha-principal" },
            h("div", { class: "linha-titulo numero", translate: "no" }, valido ? c.codigo : `${c.codigo.slice(0, 2)}••••••`),
            h("div", { class: "linha-sub" }, c.usado_em ? `Usado ${dataHora(c.usado_em)}` : valido ? `Vence ${dataHora(c.expira_em)}` : `Criado ${dataHora(c.criado_em)}`)),
          h("div", { class: "linha-lado acoes" }, h("span", { class: `selo ${cls}` }, rot), valido ? botaoCopiar(c.codigo, "Copiar", "Código copiado.") : null)));
      })));
    });
  carregar();
}
