// Página PÚBLICA de recrutamento (sem login): vagas_abertas(slug) + candidatar(...). Só essas duas RPCs são liberadas para anon.
import * as api from "../api.js";
import { h, comEstados, vazio, campo, selecao, ocupado, marcarErro, mensagemErro, limpar } from "../ui.js";
import { logoDoCla } from "../tema.js";

export async function render(main, ctx) {
  const cla = ctx.cla;
  const area = h("div");
  main.appendChild(h("section", { class: "tela" },
    h("div", { class: "entrada-marca" },
      h("img", { src: logoDoCla(cla, ctx.site.slug), alt: "", width: "112", height: "137" }),
      h("h1", { translate: "no" }, cla.nome),
      h("p", null, "Quer jogar com a gente? Vê as vagas e manda sua candidatura.")),
    area,
    ctx.papel === "anon" ? h("p", { class: "fraco pequeno" }, "Já é do clã? ", h("a", { href: "#" }, "Entra na sua conta")) : null));
  comEstados(area, () => api.rpc("vagas_abertas", { p_slug: cla.slug }), (vagas) => {
    vagas = vagas || [];
    if (vagas.length) area.appendChild(h("section", { class: "secao" }, h("h2", null, "Vagas abertas"),
      h("ul", { class: "lista" }, vagas.map((v) => h("li", null, h("div", { class: "secao pedido" },
        h("h3", null, v.titulo), v.descricao ? h("p", { class: "quebra" }, v.descricao) : null, v.requisitos ? h("p", { class: "fraco quebra" }, `Requisitos: ${v.requisitos}`) : null))))));
    else area.appendChild(vazio("Nenhuma vaga específica agora", "Mesmo assim, pode mandar sua candidatura."));
    area.appendChild(formulario(cla, vagas));
  });
}

function formulario(cla, vagas) {
  const nick = h("input", { type: "text", name: "nick", maxlength: "40", autocomplete: "nickname", spellcheck: "false", placeholder: "Igual no jogo…" });
  const id = h("input", { type: "text", name: "id_oxide", autocapitalize: "characters", maxlength: "30", autocomplete: "off", spellcheck: "false", placeholder: "Ex.: 02-LJ1-GR4" });
  const vaga = vagas.length ? selecao([["", "Qualquer vaga"], ...vagas.map((v) => [v.id, v.titulo])], "", { name: "vaga" }) : null;
  const msg = h("textarea", { name: "mensagem", maxlength: "500", rows: "3", autocomplete: "off", placeholder: "Quando você joga, o que gosta de fazer…" });
  const contato = h("input", { type: "text", name: "contato", maxlength: "100", autocomplete: "off", placeholder: "Discord, nick no jogo…" });
  const enviar = h("button", { type: "submit", class: "botao botao-cheio" }, "Mandar candidatura");
  const erro = h("p", { class: "erro-campo", role: "alert", hidden: true });
  id.addEventListener("input", () => { id.value = id.value.replace(/\D/g, ""); });
  const form = h("form", { class: "form bloco", novalidate: true, onsubmit: async (ev) => {
    ev.preventDefault();
    erro.hidden = true;
    [nick, id].forEach((i) => marcarErro(i, null));
    if (nick.value.trim().length < 2) { marcarErro(nick, "Digita seu nick."); nick.focus(); return; }
    if (!/^[0-9A-Z]{1,8}(-[0-9A-Z]{1,8}){0,5}$/.test(id.value.toUpperCase())) { marcarErro(id, "Digita o ID como aparece no jogo. Ex.: 02-LJ1-GR4"); id.focus(); return; }
    await ocupado(enviar, async () => {
      try {
        await api.rpc("candidatar", { p_slug: cla.slug, p_nick: nick.value.trim(), p_id_oxide: id.value, p_mensagem: msg.value.trim() || null, p_contato: contato.value.trim() || null, p_vaga: vaga?.value || null });
        limpar(form).append(h("h2", null, "Candidatura enviada"), h("p", null, "A liderança vai olhar e falar com você pelo contato que você deixou."));
        form.classList.add("bloco-ok");
      } catch (e) { erro.textContent = mensagemErro(e); erro.hidden = false; }
    }, "Enviando…");
  } },
    h("h2", null, "Candidatura"),
    h("div", { class: "grade-2" }, campo("Nick", nick), campo("ID no Oxide", id)),
    vaga ? campo("Vaga", vaga) : null,
    campo("Sobre você (opcional)", msg),
    campo("Como falar com você", contato, "Não coloca senha nem dado pessoal."),
    erro, enviar);
  return form;
}
