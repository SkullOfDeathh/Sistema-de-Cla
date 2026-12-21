// Login e cadastro: Google ou e-mail/senha. Primeiro acesso chama entrar_no_cla (no app.js).
import * as api from "../api.js";
import { h, campo, marcarErro, ocupado, iconeGoogle, mensagemErro, avisar, limpar } from "../ui.js";
import { logoDoCla } from "../tema.js";

export function render(main, ctx) {
  const cla = ctx.cla;
  let modo = "entrar"; // entrar | criar | esqueci

  const msg = h("p", { class: "erro-campo", role: "alert", hidden: true });
  const nome = h("input", { type: "text", name: "nome", autocomplete: "nickname", maxlength: "40", placeholder: "Ex.: SkullOfDeath…", spellcheck: "false" });
  const email = h("input", { type: "email", name: "email", autocomplete: "email", inputmode: "email", required: true, placeholder: "voce@email.com", spellcheck: "false" });
  const senha = h("input", { type: "password", name: "senha", autocomplete: "current-password", required: true, minlength: "6" });
  const campoNome = campo("Seu nome no clã", nome, "Pode ser o nick do jogo. Dá para mudar depois.");
  const campoEmail = campo("E-mail", email);
  const campoSenha = campo("Senha", senha, null);
  const enviar = h("button", { type: "submit", class: "botao botao-cheio" }, "Entrar");
  const linkEsqueci = h("button", { type: "button", class: "botao-link", onclick: () => trocar("esqueci") }, "Esqueci a senha");

  const abaEntrar = h("button", { type: "button", role: "tab", id: "aba-entrar", "aria-controls": "form-login", onclick: () => trocar("entrar") }, "Entrar");
  const abaCriar = h("button", { type: "button", role: "tab", id: "aba-criar", "aria-controls": "form-login", onclick: () => trocar("criar") }, "Criar conta");

  const form = h("form", { class: "form", id: "form-login", role: "tabpanel", novalidate: true, onsubmit: aoEnviar },
    campoNome, campoEmail, campoSenha, msg, enviar, linkEsqueci);

  function trocar(m) {
    modo = m;
    abaEntrar.setAttribute("aria-selected", String(m !== "criar"));
    abaCriar.setAttribute("aria-selected", String(m === "criar"));
    form.setAttribute("aria-labelledby", m === "criar" ? "aba-criar" : "aba-entrar");
    campoNome.hidden = m !== "criar";
    campoSenha.hidden = m === "esqueci";
    senha.required = m !== "esqueci";
    senha.autocomplete = m === "criar" ? "new-password" : "current-password";
    const ajudaSenha = campoSenha.querySelector(".ajuda");
    if (ajudaSenha) ajudaSenha.remove();
    if (m === "criar") campoSenha.insertBefore(h("p", { class: "ajuda" }, "Mínimo de 6 caracteres."), campoSenha.querySelector(".erro-campo"));
    linkEsqueci.hidden = m !== "entrar";
    limpar(enviar).append(m === "criar" ? "Criar conta" : m === "esqueci" ? "Mandar link de nova senha" : "Entrar");
    msg.hidden = true;
  }

  async function aoEnviar(ev) {
    ev.preventDefault();
    msg.hidden = true;
    [email, senha, nome].forEach((i) => marcarErro(i, null));
    const e = email.value.trim();
    let primeiro = null;
    if (!/^\S+@\S+\.\S+$/.test(e)) { marcarErro(email, "Digita um e-mail válido."); primeiro = primeiro || email; }
    if (modo !== "esqueci" && senha.value.length < 6) { marcarErro(senha, "A senha precisa de pelo menos 6 caracteres."); primeiro = primeiro || senha; }
    if (modo === "criar" && nome.value.trim().length < 2) { marcarErro(nome, "Digita seu nome ou nick."); primeiro = primeiro || nome; }
    if (primeiro) { primeiro.focus(); return; }
    await ocupado(enviar, async () => {
      try {
        if (modo === "entrar") {
          await api.entrarEmail(e, senha.value);
        } else if (modo === "criar") {
          const r = await api.criarConta(e, senha.value, nome.value.trim());
          if (r?.precisaConfirmar) {
            mostrarMsg(`Conta criada. Abre o e-mail ${e} e toca no link para confirmar. Depois volta e entra.`, true);
            trocar("entrar");
            mostrarMsg(`Conta criada. Abre o e-mail ${e} e toca no link para confirmar. Depois volta e entra.`, true);
          }
        } else {
          await api.esqueciSenha(e);
          mostrarMsg("Se esse e-mail tiver conta, chega um link para criar senha nova.", true);
        }
      } catch (err) {
        mostrarMsg(mensagemErro(err));
      }
    }, modo === "entrar" ? "Entrando…" : "Enviando…");
  }
  function mostrarMsg(t, ok = false) {
    msg.textContent = t;
    msg.hidden = false;
    msg.style.color = ok ? "var(--ok)" : "";
  }

  const google = h("button", { type: "button", class: "botao botao-google botao-cheio", onclick: async (ev) => {
    await ocupado(ev.currentTarget, async () => {
      try { await api.entrarGoogle(); } catch (err) { avisar(mensagemErro(err), "erro"); }
    }, "Abrindo o Google…");
  } }, iconeGoogle(), "Entrar com Google");

  const recrutando = cla?.config?.modulos?.recrutamento === true;
  main.appendChild(h("section", { class: "tela entrada" },
    h("div", { class: "entrada-marca" },
      h("img", { src: logoDoCla(cla, ctx.site.slug), alt: `Brasão do ${cla?.nome || "clã"}`, width: "112", height: "137", fetchpriority: "high" }),
      h("h1", { translate: "no" }, cla?.nome || "Clã"),
      h("p", null, "Entra com sua conta para ver metas, entregas e a ficha do clã.")),
    ctx.site.google ? google : null,
    ctx.site.google ? h("div", { class: "divisor" }, "ou com e-mail") : null,
    h("div", { class: "segmentos", role: "tablist", "aria-label": "Entrar ou criar conta" }, abaEntrar, abaCriar),
    form,
    recrutando ? h("p", { class: "fraco pequeno" }, "Quer entrar no clã? ", h("a", { href: "#recrutar" }, "Vê as vagas abertas")) : null,
  ));
  trocar("entrar");
}
