// Blacklist central (via edge function `blacklist` do próprio clã). Só com prova; níveis Relatado/Confirmado; direito de resposta.
// O front nunca fala com a central direto. #blacklist/<id_oxide> já abre a consulta.
import * as api from "../api.js";
import { h, tela, campo, selecao, ocupado, avisar, falhou, marcarErro, dataLonga, num, limpar, vazio, erroBloco, mensagemErro, pedirTexto } from "../ui.js";

const TIPOS = { roubo_cofre: "Roubo de cofre", traicao: "Traição", golpe: "Golpe", outro: "Outro" };
const NIVEL = { relatado: ["Relatado", "selo-alerta", "1 clã falou, sem moderação"], confirmado: ["Confirmado", "selo-perigo", "Moderador conferiu as provas"] };
const EXT = /\.(png|jpe?g|webp|mp4|webm|mov)$/i;

export async function render(main, ctx, param) {
  const { raiz, corpo } = tela("Blacklist central", "Ocorrências registradas pelos clãs do sistema. Toda ocorrência tem prova.");
  main.appendChild(raiz);
  const resultado = h("div", { "aria-live": "polite" });
  if (ctx.pode("blacklist_consultar")) corpo.append(formConsulta(ctx, resultado, param), resultado);
  if (ctx.pode("blacklist_registrar")) corpo.appendChild(formRegistrar(ctx));
}

function formConsulta(ctx, resultado, inicial) {
  const id = h("input", { type: "text", name: "id_oxide", autocapitalize: "characters", maxlength: "30", autocomplete: "off", spellcheck: "false", placeholder: "Ex.: 02-LJ1-GR4", value: inicial && /^[0-9A-Z-]{4,30}$/i.test(inicial) ? inicial.toUpperCase() : "" });
  id.addEventListener("input", () => { id.value = id.value.replace(/\D/g, ""); });
  const botao = h("button", { type: "submit", class: "botao botao-cheio" }, "Consultar ID");
  const consultar = async () => {
    marcarErro(id, null);
    if (!/^[0-9A-Z]{1,8}(-[0-9A-Z]{1,8}){0,5}$/.test(id.value.toUpperCase())) { marcarErro(id, "Digita o ID como aparece no jogo. Ex.: 02-LJ1-GR4"); id.focus(); return; }
    await ocupado(botao, async () => {
      try { mostrar(ctx, resultado, await api.funcao("blacklist/consultar", { id_oxide: id.value })); }
      catch (e) { limpar(resultado).appendChild(erroBloco(mensagemErro(e), consultar)); }
    }, "Consultando…");
  };
  const form = h("form", { class: "form", novalidate: true, onsubmit: (ev) => { ev.preventDefault(); consultar(); } }, campo("ID no Oxide", id), botao);
  if (id.value) setTimeout(consultar, 0);
  return form;
}

function mostrar(ctx, area, r) {
  limpar(area);
  const total = Number(r.total) || 0;
  if (!total) { area.appendChild(h("div", { class: "bloco bloco-ok" }, h("p", null, h("strong", null, `ID ${r.id_oxide}: nada na blacklist.`)), r.expiradas ? h("p", { class: "fraco" }, `${r.expiradas} ocorrência(s) expirada(s).`) : null)); return; }
  area.appendChild(h("div", { class: "bloco bloco-alerta" },
    h("p", null, h("strong", null, `ID ${r.id_oxide}: ${num(total)} ocorrência(s)`)),
    h("p", null, `${num(r.confirmadas)} confirmada(s) · ${num(r.relatadas)} relatada(s)`),
    h("p", null, `Relatado por ${num(r.clas_distintos)} clã(s) diferente(s).`)));
  area.appendChild(h("ul", { class: "lista" }, (r.ocorrencias || []).map((o) => {
    const [rot, cls, ajuda] = NIVEL[o.nivel] || [o.nivel, "selo-neutro", ""];
    const provas = h("div", { class: "form" });
    return h("li", null, h("article", { class: "secao pedido" },
      h("div", { class: "secao-titulo" }, h("h3", null, TIPOS[o.tipo] || o.tipo), h("span", { class: `selo ${cls}`, title: ajuda }, rot)),
      h("p", { class: "fraco pequeno" }, `${ajuda}. Nick na época: ${o.nick_na_epoca || "—"} · ${o.cla_autor || "clã do sistema"} · ${dataLonga(o.criado_em)}${o.expira_em ? ` · expira ${dataLonga(o.expira_em)}` : ""}`),
      h("p", { class: "quebra" }, o.descricao),
      (o.respostas || []).length ? h("div", { class: "bloco" }, h("p", null, h("strong", null, "Resposta do jogador")), o.respostas.map((x) => h("p", { class: "quebra" }, `“${x.texto}” — ${x.status === "pendente" ? "aguardando moderação" : x.status}`))) : null,
      h("div", { class: "acoes" },
        o.qtd_provas ? h("button", { type: "button", class: "botao botao-fantasma botao-pequeno", onclick: (ev) => ocupado(ev.currentTarget, async () => {
          try {
            const p = await api.funcao("blacklist/provas", { ocorrencia_id: o.id });
            limpar(provas);
            (p.urls || []).forEach((u, k) => {
              const seguro = /^(https:|data:image\/)/.test(u) ? u : null;
              if (!seguro) return;
              provas.appendChild(/\.(mp4|webm|mov)(\?|$)/i.test(u)
                ? h("a", { href: seguro, target: "_blank", rel: "noopener noreferrer" }, `Abrir vídeo ${k + 1}`)
                : h("img", { class: "previa-print", src: seguro, alt: `Prova ${k + 1}`, width: "360", height: "260", loading: "lazy" }));
            });
            provas.appendChild(h("p", { class: "fraco pequeno" }, "Links valem 5 minutos."));
          } catch (e) { falhou(e); }
        }, "Abrindo…") }, `Ver provas (${o.qtd_provas})`) : null,
        h("button", { type: "button", class: "botao botao-fantasma botao-pequeno", onclick: (ev) => responder(ev.currentTarget, o) }, "Resposta do jogador")),
      provas));
  })));
}

async function responder(botao, o) {
  const texto = await pedirTexto({ titulo: "Direito de resposta", texto: "Escreve o que o jogador disse (10 a 2000 caracteres). Vai para a moderação.", rotulo: "Resposta do jogador", sim: "Encaminhar resposta" });
  if (!texto) return;
  if (texto.length < 10) { avisar("A resposta precisa de pelo menos 10 caracteres.", "erro"); return; }
  await ocupado(botao, async () => {
    try { await api.funcao("blacklist/responder", { ocorrencia_id: o.id, texto }); avisar("Resposta encaminhada para a moderação."); }
    catch (e) { falhou(e); }
  }, "Enviando…");
}

function formRegistrar(ctx) {
  const id = h("input", { type: "text", name: "reg_id", autocapitalize: "characters", maxlength: "30", autocomplete: "off", spellcheck: "false" });
  const nick = h("input", { type: "text", name: "reg_nick", maxlength: "40", autocomplete: "off", spellcheck: "false" });
  const tipo = selecao(Object.entries(TIPOS), "roubo_cofre", { name: "tipo" });
  const desc = h("textarea", { name: "descricao", maxlength: "2000", rows: "4", autocomplete: "off", placeholder: "O que aconteceu, quando e como dá para ver nas provas…" });
  const provas = h("input", { type: "file", name: "provas", multiple: true, accept: ".png,.jpg,.jpeg,.webp,.mp4,.webm,.mov,image/*,video/*" });
  const enviar = h("button", { type: "submit", class: "botao botao-cheio" }, "Registrar ocorrência");
  const erro = h("p", { class: "erro-campo", role: "alert", hidden: true });
  id.addEventListener("input", () => { id.value = id.value.replace(/\D/g, ""); });
  return h("details", { class: "recolher" }, h("summary", null, "Registrar ocorrência"), h("div", null, h("form", { class: "form", novalidate: true, oninput: () => { ctx.sujo = true; }, onsubmit: async (ev) => {
    ev.preventDefault();
    erro.hidden = true;
    [id, nick, desc, provas].forEach((i) => marcarErro(i, null));
    const arquivos = Array.from(provas.files || []);
    let primeiro = null;
    const falha = (i, t) => { marcarErro(i, t); primeiro ||= i; };
    if (!/^[0-9A-Z]{1,8}(-[0-9A-Z]{1,8}){0,5}$/.test(id.value.toUpperCase())) falha(id, "Digita o ID como aparece no jogo. Ex.: 02-LJ1-GR4");
    if (nick.value.trim().length < 2) falha(nick, "Digita o nick.");
    if (desc.value.trim().length < 10) falha(desc, "Descreve com pelo menos 10 caracteres.");
    if (!arquivos.length) falha(provas, "Sem prova não entra. Manda pelo menos 1 print ou vídeo.");
    else if (arquivos.length > 10) falha(provas, "Máximo de 10 provas.");
    else if (arquivos.some((f) => !EXT.test(f.name) || f.size > 20 * 1024 * 1024)) falha(provas, "Só PNG, JPG, WEBP, MP4, WEBM ou MOV, até 20 MB cada.");
    if (primeiro) { primeiro.focus(); return; }
    await ocupado(enviar, async () => {
      try {
        const caminhos = [];
        for (const f of arquivos) {
          const ext = f.name.split(".").pop().toLowerCase();
          const u = await api.funcao("blacklist/upload-url", { extensao: ext });
          await api.enviarParaUrl(u.signed_url, f);
          caminhos.push(u.path);
        }
        const r = await api.funcao("blacklist/registrar", { id_oxide: id.value, nick: nick.value.trim(), tipo: tipo.value, descricao: desc.value.trim(), provas: caminhos });
        ctx.sujo = false;
        avisar(`Ocorrência registrada como ${r?.nivel === "confirmado" ? "confirmada" : "relatada"}. O moderador confere as provas.`);
        ctx.ir("blacklist");
      } catch (e) { erro.textContent = mensagemErro(e); erro.hidden = false; }
    }, "Enviando provas…");
  } },
    h("p", { class: "fraco" }, "Denúncia falsa comprovada pune o seu clã. Registra só com prova clara."),
    h("div", { class: "grade-2" }, campo("ID no Oxide", id), campo("Nick", nick)),
    campo("Tipo", tipo), campo("O que aconteceu", desc), campo("Provas (1 a 10)", provas, "Prints ou vídeos, até 20 MB cada."),
    erro, enviar)));
}
