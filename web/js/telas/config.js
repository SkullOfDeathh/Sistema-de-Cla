// Configuração do clã (config_cla): módulos liga/desliga, período da meta, dias de risco/inativo.
import * as api from "../api.js";
import { h, tela, campo, selecao, ocupado, avisar, falhou, marcarErro } from "../ui.js";
import { aplicarModo, aplicarTema } from "../tema.js";

const MODULOS = [
  ["cofre", "Cofre", "Log de depósito e retirada com aprovação."],
  ["loot", "Loot de raid", "Lançamento e divisão do loot."],
  ["calendario", "Calendário", "Eventos do clã com confirmação de presença."],
  ["wipe", "Wipe", "Datas de wipe, quem volta e funções."],
  ["defesa", "Defesa", "Escala de plantão e registro de raids."],
  ["battle", "Clan Battle", "Batalhas e pontos por membro."],
  ["aliancas", "Alianças", "Clãs amigos e acordos."],
  ["upkeep", "Upkeep", "Meta separada para o custo da base."],
  ["sucessao", "Sucessão", "Segundo em comando e decisões."],
  ["alts", "Contas alt", "Conta secundária ligada à principal."],
  ["recrutamento", "Recrutamento", "Página pública de vagas e candidaturas."],
  ["ocr", "Leitura de print", "Preenche campos lendo o print (sempre confere antes)."],
];

export async function render(main, ctx) {
  const { raiz, corpo } = tela("Configuração do clã", "Módulo desligado some do menu de todo mundo. Nada é apagado.");
  main.appendChild(raiz);
  const cfg = structuredClone(ctx.cla.config || {});
  cfg.modulos ||= {};
  const caixas = MODULOS.map(([k, rot, ajuda]) => {
    const cb = h("input", { type: "checkbox", role: "switch", name: k, checked: cfg.modulos[k] === true, "aria-describedby": `aj-${k}` });
    return [k, cb, h("label", { class: "interruptor" }, h("span", null, h("strong", null, rot), h("br"), h("span", { class: "fraco pequeno", id: `aj-${k}` }, ajuda)), cb)];
  });
  const periodo = selecao([["semanal", "Semanal"], ["diaria", "Diária"]], cfg.meta_periodo || "semanal", { name: "meta_periodo" });
  const risco = h("input", { type: "number", name: "dias_risco", inputmode: "numeric", min: "1", max: "30", value: cfg.dias_risco ?? 3 });
  const inativo = h("input", { type: "number", name: "dias_inativo", inputmode: "numeric", min: "2", max: "60", value: cfg.dias_inativo ?? 7 });
  const modoInicial = cfg.tema_modo === "claro" ? "claro" : "escuro";
  const bEscuro = h("button", { type: "button", "aria-pressed": String(modoInicial === "escuro") }, "Escuro");
  const bClaro = h("button", { type: "button", "aria-pressed": String(modoInicial === "claro") }, "Claro");
  let modo = modoInicial;
  const escolherModo = (m) => {
    modo = m;
    bEscuro.setAttribute("aria-pressed", String(m === "escuro"));
    bClaro.setAttribute("aria-pressed", String(m === "claro"));
    aplicarModo(m); // prévia na hora; só vale para todos depois de salvar
    ctx.sujo = m !== modoInicial;
  };
  bEscuro.addEventListener("click", () => escolherModo("escuro"));
  bClaro.addEventListener("click", () => escolherModo("claro"));
  const salvar = h("button", { type: "submit", class: "botao botao-cheio" }, "Salvar configuração");

  const form = h("form", { class: "form", novalidate: true, oninput: () => { ctx.sujo = true; }, onsubmit: async (ev) => {
    ev.preventDefault();
    marcarErro(inativo, null);
    if (Number(inativo.value) <= Number(risco.value)) { marcarErro(inativo, "Inativo precisa de mais dias que risco."); inativo.focus(); return; }
    const novo = { ...cfg, tema_modo: modo, meta_periodo: periodo.value, dias_risco: Number(risco.value), dias_inativo: Number(inativo.value), modulos: { ...cfg.modulos } };
    for (const [k, cb] of caixas) novo.modulos[k] = cb.checked;
    await ocupado(salvar, async () => {
      try {
        await api.atualizar("clas", { config: novo }, [["id", "eq", ctx.cla.id]]);
        ctx.cla.config = novo;
        aplicarTema(ctx.cla, ctx.site.slug);
        ctx.sujo = false;
        avisar("Configuração salva.");
        await ctx.recarregar();
      } catch (e) { falhou(e); }
    });
  } },
    h("section", { class: "secao", "aria-labelledby": "t-aparencia" },
      h("h2", { id: "t-aparencia" }, "Aparência"),
      h("div", { class: "segmentos", role: "group", "aria-label": "Tema do site" }, bEscuro, bClaro),
      h("p", { class: "fraco pequeno" }, "Vale para todos do clã. A prévia aparece na hora; salva para aplicar.")),
    h("section", { class: "secao" }, h("h2", null, "Módulos"), h("div", { class: "lista" }, caixas.map(([, , el]) => el))),
    h("section", { class: "secao" }, h("h2", null, "Farm e atividade"),
      campo("Período da meta", periodo, "A meta em si só muda quando a liderança define. Nunca sozinha."),
      h("div", { class: "grade-2" }, campo("Dias até “em risco”", risco), campo("Dias até “inativo”", inativo)),
      h("p", { class: "fraco pequeno" }, "Conta dias sem entrega aprovada. Ausência avisada pausa a contagem.")),
    salvar);
  corpo.appendChild(form);
}
