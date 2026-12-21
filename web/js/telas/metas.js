// Metas e recursos (farm_metas). A meta NUNCA muda sozinha: só muda quando alguém salva aqui.
import * as api from "../api.js";
import { h, tela, comEstados, vazio, campo, selecao, ocupado, avisar, falhou, num, dataLonga, hojeISO, marcarErro, confirmar } from "../ui.js";

export async function render(main, ctx) {
  const { raiz, corpo } = tela("Metas e recursos");
  main.appendChild(raiz);
  corpo.appendChild(h("div", { class: "bloco bloco-acao" },
    h("p", null, h("strong", null, "A meta nunca muda sozinha.")),
    h("p", { class: "fraco" }, "Meta 0 tira a meta daquele recurso. O sistema não aumenta nem diminui a meta por conta própria. Ela só muda quando alguém com permissão salva aqui, e a mudança fica no histórico.")));
  const area = h("div");
  corpo.appendChild(area);
  const periodoPadrao = ctx.cla.config?.meta_periodo === "diaria" ? "diaria" : "semanal";
  comEstados(area, async () => {
    const [recursos, metas] = await Promise.all([
      api.ler("recursos", { select: "*", ordem: [["ordem", true], ["nome", true]] }),
      api.rpc("metas_atuais"),
    ]);
    return { recursos, metas };
  }, ({ recursos, metas }) => {
    area.append(secaoMetas(ctx, recursos.filter((r) => r.ativo !== false), metas, periodoPadrao), secaoRecursos(ctx, recursos));
  });
}

function secaoMetas(ctx, recursos, metas, periodoPadrao) {
  const sec = h("section", { class: "secao" }, h("h2", null, "Meta atual"));
  if (!recursos.length) { sec.appendChild(vazio("Cadastra os recursos primeiro", "Ex.: Pedra, Madeira, Enxofre. Depois define a meta de cada um.")); return sec; }
  const nome = (id) => recursos.find((r) => r.id === id)?.nome || "Recurso";
  const vigentes = (metas || []).filter((m) => m.quantidade > 0);
  sec.appendChild(vigentes.length
    ? h("ul", { class: "lista" }, vigentes.map((m) => h("li", null, h("div", { class: "linha" },
        h("div", { class: "linha-principal" }, h("div", { class: "linha-titulo" }, m.recurso || nome(m.recurso_id)),
          h("div", { class: "linha-sub" }, `${m.periodo === "diaria" ? "Por dia" : "Por semana"} · ${m.grupo && m.grupo !== "todos" ? `grupo ${m.grupo}` : "todos"} · desde ${dataLonga(m.vigente_desde)}`)),
        h("span", { class: "linha-lado numero" }, num(m.quantidade))))))
    : vazio("Nenhuma meta definida", "Ninguém tem meta até você definir."));

  const recurso = selecao(recursos.map((r) => [r.id, r.nome]), recursos[0].id, { name: "recurso" });
  const periodo = selecao([["semanal", "Por semana"], ["diaria", "Por dia"]], periodoPadrao, { name: "periodo" });
  const grupo = selecao([["todos", "Todos"], ["elite", "Elite"], ["casual", "Casual"]], "todos", { name: "grupo" });
  const qtd = h("input", { type: "text", inputmode: "numeric", name: "quantidade", autocomplete: "off", placeholder: "Ex.: 20000…" });
  const desde = h("input", { type: "date", name: "vigente_desde", value: hojeISO() });
  qtd.addEventListener("input", () => { qtd.value = qtd.value.replace(/\D/g, "").slice(0, 9); ctx.sujo = true; });
  const salvar = h("button", { type: "submit", class: "botao botao-cheio" }, "Salvar meta");
  sec.appendChild(h("form", { class: "form bloco", novalidate: true, onsubmit: async (ev) => {
    ev.preventDefault();
    marcarErro(qtd, null);
    const q = Number(qtd.value);
    if (qtd.value === "") { marcarErro(qtd, "Digita a quantidade."); qtd.focus(); return; }
    const ok = await confirmar({ titulo: "Mudar a meta?", texto: `${nome(recurso.value)}: ${num(q)} ${periodo.value === "diaria" ? "por dia" : "por semana"}${grupo.value !== "todos" ? ` para o grupo ${grupo.value}` : " para todos"}, a partir de ${dataLonga(desde.value)}. Todo mundo vê a meta nova.`, sim: "Salvar meta" });
    if (!ok) return;
    await ocupado(salvar, async () => {
      try {
        await api.rpc("definir_meta", { p_periodo: periodo.value, p_recurso_id: recurso.value, p_quantidade: q, p_grupo: grupo.value, p_vigente_desde: desde.value });
        ctx.sujo = false;
        avisar("Meta salva.");
        ctx.ir("metas");
      } catch (e) { falhou(e); }
    });
  } },
    h("h3", null, "Definir meta"),
    h("div", { class: "grade-2" }, campo("Recurso", recurso), campo("Quantidade", qtd)),
    h("div", { class: "grade-2" }, campo("Período", periodo), campo("Grupo", grupo)),
    campo("Vale a partir de", desde),
    salvar));
  return sec;
}

function secaoRecursos(ctx, recursos) {
  const nome = h("input", { type: "text", name: "nome_recurso", maxlength: "30", autocomplete: "off", placeholder: "Ex.: Enxofre…" });
  const add = h("button", { type: "submit", class: "botao botao-fantasma" }, "Adicionar recurso");
  return h("section", { class: "secao" },
    h("h2", null, "Recursos do farm"),
    recursos.length ? h("ul", { class: "lista" }, recursos.map((r) => h("li", null, h("div", { class: "linha" },
      h("div", { class: "linha-principal" }, h("div", { class: "linha-titulo" }, r.nome), h("div", { class: "linha-sub" }, r.ativo === false ? "Desligado" : "Em uso")),
      h("button", { type: "button", class: "botao botao-fantasma botao-pequeno", onclick: (ev) => ocupado(ev.currentTarget, async () => {
        try {
          await api.rpc("salvar_recurso", { p_id: r.id, p_nome: r.nome, p_icone: r.icone ?? null, p_ativo: r.ativo === false });
          avisar(r.ativo === false ? `${r.nome} voltou.` : `${r.nome} desligado. O histórico fica.`);
          ctx.ir("metas");
        } catch (e) { falhou(e); }
      }) }, r.ativo === false ? "Religar" : "Desligar"))))) : null,
    h("form", { class: "form", novalidate: true, onsubmit: async (ev) => {
      ev.preventDefault();
      marcarErro(nome, null);
      if (nome.value.trim().length < 2) { marcarErro(nome, "Digita o nome do recurso."); nome.focus(); return; }
      await ocupado(add, async () => {
        try {
          await api.rpc("salvar_recurso", { p_id: null, p_nome: nome.value.trim(), p_icone: null, p_ativo: true });
          avisar("Recurso adicionado.");
          ctx.ir("metas");
        } catch (e) { falhou(e); }
      });
    } }, campo("Novo recurso", nome), add));
}
