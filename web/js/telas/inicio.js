// Início do SEGUIDOR. Regra 1: nenhuma consulta aqui (só o perfil, já carregado no boot).
import { h } from "../ui.js";
import { logoDoCla } from "../tema.js";

export function chavePedido(ctx) { return `pedido-enviado:${ctx.cla.id}:${ctx.user.id}`; }

export function render(main, ctx) {
  const nome = ctx.perfil?.display_name || "";
  const enviado = localStorage.getItem(chavePedido(ctx));
  main.appendChild(h("section", { class: "tela" },
    h("div", { class: "entrada-marca" },
      h("img", { src: logoDoCla(ctx.cla, ctx.site.slug), alt: "", width: "112", height: "137" }),
      h("h1", null, nome ? `Bem-vindo, ${nome}` : "Bem-vindo"),
      h("p", null, `Você entrou no site do ${ctx.cla.nome} como seguidor.`)),
    enviado
      ? h("div", { class: "bloco bloco-ok", role: "status" },
          h("h2", null, "Pedido enviado"),
          h("p", null, "A liderança vai validar seu ID no Oxide e decidir. Quando aprovarem, entra de novo aqui e as telas do clã aparecem."),
          h("a", { class: "botao botao-fantasma botao-cheio", href: "#codigo" }, "Ver meu pedido"))
      : h("div", { class: "bloco bloco-acao" },
          h("h2", null, "Já é do clã?"),
          h("p", null, "Pede o código de entrada para um oficial no jogo e toca abaixo."),
          h("a", { class: "botao botao-cheio", href: "#codigo" }, "Tenho um código")),
    h("div", { class: "secao" },
      h("h2", null, "Como funciona"),
      h("ol", { class: "passos" },
        h("li", null, h("span", null, "Um oficial te passa um código de entrada. Vale 48 horas e só uma vez.")),
        h("li", null, h("span", null, "Você manda o print do seu perfil no jogo, com nick e ID.")),
        h("li", null, h("span", null, "A liderança confere o ID no Oxide e aprova. Aí você vira membro.")))),
  ));
}
