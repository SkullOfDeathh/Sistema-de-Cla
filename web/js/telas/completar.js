// Primeiro acesso (qualquer login): completa o perfil antes de entrar.
// Regra 1: nada aqui consulta ID no Oxide nem blacklist.
import * as api from "../api.js";
import { h, campo, marcarErro, ocupado, mensagemErro, avisar } from "../ui.js";
import { logoDoCla } from "../tema.js";

export function render(main, ctx, aoConcluir) {
  const p = ctx.perfil || {};
  const nome = h("input", { id: "cp-nome", type: "text", maxlength: "40", autocomplete: "nickname", required: true, value: p.display_name || "" });
  const nick = h("input", { id: "cp-nick", type: "text", maxlength: "40", autocomplete: "off", autocapitalize: "off", spellcheck: "false", required: true, value: p.nick_jogo || "" });
  const contato = h("input", { id: "cp-contato", type: "text", maxlength: "60", autocomplete: "off", value: p.contato || "" });

  const form = h("form", { class: "form", novalidate: true, onsubmit: async (ev) => {
    ev.preventDefault();
    let ok = true;
    if (nome.value.trim().length < 2) { marcarErro(nome, "Digita como te chamam."); ok = false; } else marcarErro(nome, null);
    if (nick.value.trim().length < 2) { marcarErro(nick, "Digita seu nick no jogo."); ok = false; } else marcarErro(nick, null);
    if (!ok) return;
    await ocupado(ev.submitter || form.querySelector("button"), async () => {
      try {
        await api.rpc("completar_perfil", { p_nome: nome.value.trim(), p_nick: nick.value.trim(), p_contato: contato.value.trim() || null });
        avisar("Perfil salvo.");
        await aoConcluir();
      } catch (err) { avisar(mensagemErro(err), "erro"); }
    }, "Salvando…");
  } },
    campo("Como te chamam", nome, "Aparece para a liderança e no clã."),
    campo("Nick no Oxide", nick, "Do jeito que está no jogo. O ID você manda depois, com o código de entrada."),
    campo("Contato (opcional)", contato, "Discord ou WhatsApp. Só a liderança vê."),
    h("button", { type: "submit", class: "botao botao-cheio" }, "Salvar e entrar"),
  );

  main.appendChild(h("section", { class: "tela entrada" },
    h("div", { class: "entrada-marca" },
      h("img", { src: logoDoCla(ctx.cla, ctx.site.slug), alt: "", width: "96", height: "134" }),
      h("h1", null, "Completa seu perfil"),
      h("p", null, "Só uma vez. Depois disso você entra direto.")),
    form,
  ));
  nome.focus();
}
