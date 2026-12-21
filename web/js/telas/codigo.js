// "Tenho um código" — seguidor pede promoção. Print do perfil → OCR pré-preenche → membro confere → pedir_promocao.
// Regra 1: aqui NÃO se consulta ID nem blacklist; isso roda quando o oficial abre o pedido.
import * as api from "../api.js";
import { h, campo, marcarErro, ocupado, avisar, mensagemErro, tela, seloStatus, dataHora, limpar, icone } from "../ui.js";
import { chavePedido } from "./inicio.js";

export async function render(main, ctx) {
  const { raiz, corpo } = tela("Tenho um código", "Manda o print do seu perfil no jogo. A liderança confere e aprova.");
  main.appendChild(raiz);
  // Só o próprio pedido (dado do próprio usuário), para não pedir duas vezes.
  let ultimo = null;
  try {
    ultimo = await api.ler("pedidos_promocao", {
      select: "id, status, validacao, nick, id_oxide, motivo, criado_em",
      filtros: [["user_id", "eq", ctx.user.id]], ordem: [["criado_em", false]], limite: 1, um: true,
    });
  } catch { ultimo = null; }

  if (ultimo && ultimo.status === "aberto") {
    corpo.appendChild(h("div", { class: "bloco bloco-ok" },
      h("h2", null, "Seu pedido está com a liderança"),
      h("dl", { class: "carteirinha-campos" },
        h("div", null, h("dt", null, "Nick"), h("dd", null, ultimo.nick)),
        h("div", null, h("dt", null, "ID no Oxide"), h("dd", { class: "numero" }, ultimo.id_oxide)),
        h("div", null, h("dt", null, "Enviado"), h("dd", null, dataHora(ultimo.criado_em))),
        h("div", null, h("dt", null, "Situação"), h("dd", null, seloStatus("pendente")))),
      h("p", { class: "fraco" }, "Não precisa mandar de novo. Quando aprovarem, sai e entra no site para ver as telas do clã.")));
    return;
  }
  localStorage.removeItem(chavePedido(ctx));
  if (ultimo && ultimo.status === "recusado") {
    corpo.appendChild(h("div", { class: "bloco bloco-alerta", role: "status" },
      h("h2", null, "Seu último pedido foi recusado"),
      ultimo.motivo ? h("p", null, `Motivo: ${ultimo.motivo}`) : null,
      h("p", { class: "fraco" }, "Pede um código novo e manda de novo, conferindo nick e ID.")));
  }
  corpo.appendChild(formulario(ctx));
}

function formulario(ctx) {
  const codigo = h("input", { type: "text", name: "codigo", autocomplete: "off", autocapitalize: "characters", spellcheck: "false", maxlength: "12", placeholder: "Ex.: 7F3A9C21…", required: true });
  const arquivo = h("input", { type: "file", name: "print", accept: "image/*", required: true });
  const previa = h("img", { class: "previa-print", alt: "Prévia do print do perfil", hidden: true, width: "360", height: "260" });
  const estadoOcr = h("p", { class: "ocr-selo", "aria-live": "polite" });
  const idOxide = h("input", { type: "text", name: "id_oxide", autocomplete: "off", autocapitalize: "characters", maxlength: "30", placeholder: "Ex.: 02-LJ1-GR4", required: true, spellcheck: "false" });
  const nick = h("input", { type: "text", name: "nick", autocomplete: "off", maxlength: "40", placeholder: "Ex.: 4Alvs", required: true, spellcheck: "false", value: ctx.perfil?.nick_jogo || "" });
  const confere = h("input", { type: "checkbox", name: "confere", required: true });
  const enviar = h("button", { type: "submit", class: "botao botao-cheio" }, "Enviar pedido");
  const msg = h("p", { class: "erro-campo", role: "alert", hidden: true });
  let ocr = { nick: null, id: null, confianca: null };
  let urlPrevia = null;

  codigo.addEventListener("input", () => { codigo.value = codigo.value.toUpperCase().replace(/[^A-Z0-9]/g, ""); ctx.sujo = true; });
  idOxide.addEventListener("input", () => { idOxide.value = idOxide.value.toUpperCase().replace(/[^0-9A-Z-]/g, ""); ctx.sujo = true; });
  nick.addEventListener("input", () => { ctx.sujo = true; });

  arquivo.addEventListener("change", async () => {
    const f = arquivo.files?.[0];
    if (urlPrevia) URL.revokeObjectURL(urlPrevia);
    if (!f) { previa.hidden = true; return; }
    ctx.sujo = true;
    urlPrevia = URL.createObjectURL(f);
    previa.src = urlPrevia;
    previa.hidden = false;
    marcarErro(arquivo, null);
    if (ctx.cla?.config?.modulos?.ocr === false) { estadoOcr.textContent = "Digita nick e ID olhando o print."; return; }
    limpar(estadoOcr).append(h("span", { class: "girando", "aria-hidden": "true" }), "Lendo o print…");
    try {
      const { lerPerfil } = await import("../ocr.js");
      ocr = await lerPerfil(f, (p) => { estadoOcr.lastChild.textContent = `Lendo o print… ${p}%`; });
      let preencheu = [];
      if (ocr.id && !idOxide.value) { idOxide.value = ocr.id; preencheu.push("ID"); }
      if (ocr.nick && !nick.value) { nick.value = ocr.nick; preencheu.push("nick"); }
      limpar(estadoOcr).append(preencheu.length
        ? `Preenchido pelo print: ${preencheu.join(" e ")}. Confere se está igual ao jogo.`
        : "Não deu para ler com segurança. Digita nick e ID olhando o print.");
    } catch (e) {
      ocr = { nick: null, id: null, confianca: null };
      limpar(estadoOcr).append(mensagemErro(e));
    }
  });

  async function aoEnviar(ev) {
    ev.preventDefault();
    msg.hidden = true;
    [codigo, arquivo, idOxide, nick].forEach((i) => marcarErro(i, null));
    let primeiro = null;
    const erro = (i, t) => { marcarErro(i, t); primeiro = primeiro || i; };
    if (codigo.value.length < 6) erro(codigo, "Digita o código que o oficial passou.");
    if (!arquivo.files?.[0]) erro(arquivo, "Escolhe o print do seu perfil.");
    if (!/^[0-9A-Z]{1,8}(-[0-9A-Z]{1,8}){0,5}$/.test(idOxide.value) || idOxide.value.length < 4) erro(idOxide, "Digita o ID como aparece no jogo. Ex.: 02-LJ1-GR4");
    if (nick.value.trim().length < 2) erro(nick, "Digita seu nick.");
    if (!confere.checked) { msg.textContent = "Marca que você conferiu nick e ID."; msg.hidden = false; primeiro = primeiro || confere; }
    if (primeiro) { primeiro.focus(); return; }

    await ocupado(enviar, async () => {
      try {
        const { paraJpeg, caminhoPrint } = await import("../ocr.js");
        const blob = await paraJpeg(arquivo.files[0]);
        const caminho = await api.enviarPrint(caminhoPrint(ctx.cla.id, ctx.user.id), blob);
        await api.rpc("pedir_promocao", {
          p_codigo: codigo.value, p_id_oxide: idOxide.value, p_nick: nick.value.trim(), p_print_path: caminho,
          p_ocr_nick: ocr.lidos?.nick ?? null, p_ocr_id: ocr.lidos?.id ?? null, p_ocr_confianca: ocr.confianca ?? null,
        });
        ctx.sujo = false;
        localStorage.setItem(chavePedido(ctx), "1");
        avisar("Pedido enviado. Agora é com a liderança.");
        ctx.ir("inicio");
      } catch (e) {
        msg.textContent = mensagemErro(e);
        msg.hidden = false;
      }
    }, "Enviando…");
  }

  return h("form", { class: "form", novalidate: true, onsubmit: aoEnviar },
    campo("Código de entrada", codigo, "Vale 48 horas e só uma vez."),
    campo("Print do seu perfil no jogo", arquivo, "Abre o perfil no Oxide, tira print mostrando nick e ID."),
    previa,
    estadoOcr,
    ctx.perfil?.nick_jogo
      ? campo("ID no Oxide", idOxide, `Nick: ${ctx.perfil.nick_jogo} (do seu perfil).`)
      : h("div", { class: "grade-2" }, campo("ID no Oxide", idOxide), campo("Nick", nick)),
    h("label", { class: "marcador" }, confere, h("span", null, "Conferi: nick e ID estão iguais ao jogo.")),
    msg,
    enviar,
    h("p", { class: "fraco pequeno" }, icone("defesa"), " A liderança valida seu ID no Oxide antes de aprovar."));
}
