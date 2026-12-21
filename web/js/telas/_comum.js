// Peças compartilhadas entre telas.
import * as api from "../api.js";
import { h, STATUS_FICHA, dataLonga, num, icone, campo, marcarErro, avisar, mensagemErro, limpar } from "../ui.js";
import { logoDoCla } from "../tema.js";

export function carteirinha(m, ctx) {
  return h("article", { class: "carteirinha", "aria-label": `Carteirinha de ${m.nick}` },
    h("img", { class: "carteirinha-marca", src: logoDoCla(ctx.cla, ctx.site.slug), alt: "", width: "170", height: "208" }),
    h("div", { class: "carteirinha-topo" },
      h("span", { class: "carteirinha-cla", translate: "no" }, ctx.cla.tag ? `[${ctx.cla.tag}] ${ctx.cla.nome}` : ctx.cla.nome),
      m.patente ? h("span", { class: "carteirinha-patente" }, m.patente) : null),
    h("p", { class: "carteirinha-nick", translate: "no" }, m.nick),
    h("dl", { class: "carteirinha-campos" },
      h("div", null, h("dt", null, "ID no Oxide"), h("dd", null, m.id_oxide || "Só a liderança vê")),
      h("div", null, h("dt", null, "Grupo"), h("dd", null, m.grupo || "—")),
      h("div", null, h("dt", null, "Entrou em"), h("dd", null, dataLonga(m.entrou_em))),
      m.idade ? h("div", null, h("dt", null, "Idade"), h("dd", null, String(m.idade))) : null),
    h("span", { class: `carteirinha-carimbo st-${m.status}` }, m.lider_supremo ? "Líder supremo" : STATUS_FICHA[m.status] || m.status));
}

/** Lista de recursos do clã (tabela `recursos`). */
export async function recursosAtivos() {
  const r = await api.ler("recursos", { select: "*", ordem: [["ordem", true], ["nome", true]] });
  return (r || []).filter((x) => x.ativo !== false);
}

/** Campo de print com prévia + hash + OCR opcional de números. Retorna { el, obter(), limpar() }. */
export function campoPrint(ctx, { rotulo = "Print (opcional)", ajuda = "Ajuda a liderança a conferir.", ocrNumeros = false, aoLerNumeros = null, obrigatorio = false } = {}) {
  const input = h("input", { type: "file", accept: "image/*", name: "print", required: obrigatorio });
  const previa = h("img", { class: "previa-print", alt: "Prévia do print", hidden: true, width: "360", height: "260" });
  const estado = h("p", { class: "ocr-selo", "aria-live": "polite" });
  let hash = null, url = null, ocr = null;
  input.addEventListener("change", async () => {
    const f = input.files?.[0];
    if (url) URL.revokeObjectURL(url);
    hash = null; ocr = null;
    limpar(estado);
    if (!f) { previa.hidden = true; return; }
    ctx.sujo = true;
    url = URL.createObjectURL(f);
    previa.src = url;
    previa.hidden = false;
    const mod = await import("../ocr.js");
    hash = await mod.hashArquivo(f);
    if (ocrNumeros && ctx.cla?.config?.modulos?.ocr !== false) {
      limpar(estado).append(h("span", { class: "girando", "aria-hidden": "true" }), "Lendo números do print…");
      try {
        ocr = await mod.lerNumeros(f);
        limpar(estado).append(ocr.numeros.length ? `Achei ${ocr.numeros.length} número(s) no print. Confere os campos.` : "Não deu para ler números com segurança. Digita na mão.");
        if (aoLerNumeros) aoLerNumeros(ocr);
      } catch (e) { limpar(estado).append(mensagemErro(e)); }
    }
  });
  return {
    el: h("div", { class: "form" }, campo(rotulo, input, ajuda), previa, estado),
    input,
    async enviar() {
      const f = input.files?.[0];
      if (!f) return { print_path: null, print_hash: null, ocr: null };
      const mod = await import("../ocr.js");
      const blob = await mod.paraJpeg(f);
      const caminho = await api.enviarPrint(mod.caminhoPrint(ctx.cla.id, ctx.user.id), blob);
      return { print_path: caminho, print_hash: hash || (await mod.hashArquivo(f)), ocr };
    },
    erro(msg) { marcarErro(input, msg); },
  };
}

/** Aviso de print repetido devolvido pelo banco (campo print_repetido / repetido). */
export function avisoPrintRepetido(r) {
  if (r && (r.print_repetido || r.repetido)) avisar("Esse print já foi usado antes. A liderança vai ver o aviso.", "erro", 7000);
}

export function nomeRecurso(recursos, id) {
  return recursos.find((r) => r.id === id)?.nome || "Recurso";
}

export function itensTexto(itens, recursos) {
  return (itens || []).map((i) => `${num(i.qtd)} ${nomeRecurso(recursos, i.recurso_id)}`).join(", ");
}

export { icone };

/** Itens de uma entrega como fichas com ícone ("3.500 Pedra"). */
export function itensChips(itens, recursos, ctx) {
  return h("ul", { class: "chips-itens" }, (itens || []).map((i) => {
    const r = recursos.find((x) => x.id === i.recurso_id);
    return h("li", { class: "chip-item" }, iconeRecurso(r, ctx), h("strong", { class: "numero" }, num(i.qtd)), h("span", null, r?.nome || "Recurso"));
  }));
}

/** Membros não-saídos do clã (membros_publico). Falha silenciosa → [] (ex.: patente sem membros_ver). */
export async function membrosAtivos() {
  const l = await api.ler("membros_publico", { select: "id, nick, status, alt_de, lider_supremo, patente, patente_ordem", ordem: [["nick", true]] }).catch(() => []);
  return (l || []).filter((m) => m.status !== "saiu");
}
export function mapaNicks(membros) {
  const m = new Map(membros.map((x) => [x.id, x.nick]));
  return (id) => m.get(id) || "Membro";
}

/** Botão que pede motivo e chama a RPC. */
export function botaoComMotivo({ rotulo, titulo, texto, sim, rpc, args, ok, classe = "botao botao-fantasma botao-pequeno", aoFim }) {
  return h("button", { type: "button", class: classe, onclick: async (ev) => {
    const botao = ev.currentTarget;
    const { pedirTexto, ocupado, falhou, avisar } = await import("../ui.js");
    const motivo = await pedirTexto({ titulo, texto, rotulo: "Motivo", sim: sim || rotulo });
    if (!motivo) return;
    await ocupado(botao, async () => {
      try { await api.rpc(rpc, { ...args, p_motivo: motivo }); avisar(ok || "Feito."); aoFim?.(); }
      catch (e) { falhou(e); }
    }, "Salvando…");
  } }, rotulo);
}

/** Botão de ação direta (sem motivo). */
export function botaoAcao({ rotulo, rpc, args, ok, classe = "botao botao-fantasma botao-pequeno", aoFim, confirmarTexto }) {
  return h("button", { type: "button", class: classe, onclick: async (ev) => {
    const botao = ev.currentTarget;
    const { ocupado, falhou, avisar, confirmar } = await import("../ui.js");
    if (confirmarTexto && !(await confirmar({ titulo: `${rotulo}?`, texto: confirmarTexto, sim: rotulo }))) return;
    await ocupado(botao, async () => {
      try { await api.rpc(rpc, args); avisar(ok || "Feito."); aoFim?.(); }
      catch (e) { falhou(e); }
    }, "Salvando…");
  } }, rotulo);
}

/** Linhas dinâmicas item + quantidade. Retorna { el, valores() }. */
export function linhasItens({ rotuloItem = "Item", sugestoes = [], inicial = 1 } = {}) {
  const lista = h("div", { class: "form" });
  const idLista = `sug-${Math.random().toString(36).slice(2, 7)}`;
  const dl = h("datalist", { id: idLista }, sugestoes.map((s) => h("option", { value: s })));
  const linhas = [];
  const add = () => {
    const item = h("input", { type: "text", name: "item", maxlength: "60", autocomplete: "off", list: idLista, placeholder: "Ex.: C4…" });
    const qtd = h("input", { type: "text", inputmode: "numeric", name: "qtd", autocomplete: "off", placeholder: "0" });
    qtd.addEventListener("input", () => { qtd.value = qtd.value.replace(/\D/g, "").slice(0, 9); });
    const n = linhas.length + 1;
    const linha = h("div", { class: "grade-2" },
      h("div", { class: "campo" }, h("label", { for: `${idLista}-i${n}` }, `${rotuloItem} ${n}`), Object.assign(item, { id: `${idLista}-i${n}` })),
      h("div", { class: "campo" }, h("label", { for: `${idLista}-q${n}` }, "Quantidade"), Object.assign(qtd, { id: `${idLista}-q${n}` })));
    linhas.push({ item, qtd });
    lista.appendChild(linha);
  };
  for (let i = 0; i < inicial; i++) add();
  const mais = h("button", { type: "button", class: "botao botao-fantasma botao-pequeno", onclick: add }, `Mais um ${rotuloItem.toLowerCase()}`);
  return {
    el: h("div", { class: "form" }, dl, lista, mais),
    valores: () => linhas.map((l) => ({ item: l.item.value.trim(), qtd: Number(l.qtd.value) || 0 })).filter((x) => x.item && x.qtd > 0),
  };
}

/** datetime-local → ISO com fuso (timestamptz). */
export function paraISO(valorLocal) { return valorLocal ? new Date(valorLocal).toISOString() : null; }
export function localAgora(horas = 0) {
  const d = new Date(Date.now() + horas * 36e5);
  d.setMinutes(d.getMinutes() - d.getTimezoneOffset());
  return d.toISOString().slice(0, 16);
}

/** Ícone do recurso (recursos.icone): arquivo em web/temas/<slug>/ ou emoji. Decorativo. */
export function iconeRecurso(r, ctx) {
  const ic = (r && (r.icone || "")).trim();
  if (!ic) return null;
  if (/^[a-z0-9][a-z0-9._-]{0,60}\.(png|webp|svg|jpe?g)$/i.test(ic)) {
    const slug = /^[a-z0-9-]{2,40}$/.test(ctx.site.slug) ? ctx.site.slug : "lobo";
    return h("img", { class: "icone-recurso", src: `temas/${slug}/${ic}`, alt: "", width: "22", height: "22", loading: "lazy" });
  }
  return ic.length <= 4 ? h("span", { class: "icone-recurso", "aria-hidden": "true" }, ic) : null;
}
