// Alianças: clãs amigos e acordos registrados.
import * as api from "../api.js";
import { h, tela, comEstados, vazio, campo, ocupado, avisar, falhou, marcarErro, dataLonga, hojeISO } from "../ui.js";
import { botaoComMotivo } from "./_comum.js";

const ST = { ativa: ["Ativa", "selo-ok"], suspensa: ["Suspensa", "selo-alerta"], encerrada: ["Encerrada", "selo-neutro"], vigente: ["Vigente", "selo-ok"], encerrado: ["Encerrado", "selo-neutro"], quebrado: ["Quebrado", "selo-perigo"], anulado: ["Anulado", "selo-neutro"] };
const selo = (s) => h("span", { class: `selo ${(ST[s] || [])[1] || "selo-neutro"}` }, (ST[s] || [s])[0]);

export async function render(main, ctx) {
  const { raiz, corpo } = tela("Alianças", "Clãs amigos e o que foi combinado com cada um.");
  main.appendChild(raiz);
  const area = h("div");
  corpo.appendChild(area);
  const aoFim = () => ctx.ir("aliancas");
  const g = ctx.pode("aliancas_gerenciar");
  comEstados(area, async () => {
    const [aliancas, acordos] = await Promise.all([
      api.ler("aliancas", { select: "*", ordem: [["status", true], ["nome_cla", true]] }),
      api.ler("aliancas_acordos", { select: "*", ordem: [["criado_em", false]] }),
    ]);
    return { aliancas, acordos };
  }, ({ aliancas, acordos }) => {
    if (g) area.appendChild(formAlianca(aoFim));
    if (!aliancas.length) { area.appendChild(vazio("Nenhuma aliança registrada", g ? "Registra o primeiro clã amigo." : null)); return; }
    area.appendChild(h("ul", { class: "lista" }, aliancas.map((a) => h("li", null, h("article", { class: "secao pedido" },
      h("div", { class: "secao-titulo" }, h("h3", { translate: "no" }, a.tag ? `[${a.tag}] ${a.nome_cla}` : a.nome_cla), selo(a.status)),
      a.contato ? h("p", { class: "fraco pequeno" }, `Contato: ${a.contato}`) : null,
      a.obs ? h("p", { class: "fraco" }, a.obs) : null,
      h("h4", null, "Acordos"),
      (() => {
        const ac = acordos.filter((x) => x.alianca_id === a.id);
        return ac.length ? h("ul", { class: "lista" }, ac.map((x) => h("li", null, h("div", { class: "linha" },
          h("div", { class: "linha-principal" }, h("div", { class: "linha-titulo quebra" }, x.texto), h("div", { class: "linha-sub" }, `Desde ${dataLonga(x.vigencia_inicio)}${x.vigencia_fim ? ` até ${dataLonga(x.vigencia_fim)}` : ""}`)),
          h("div", { class: "linha-lado acoes" }, selo(x.status),
            g && x.status === "vigente" ? [
              botaoComMotivo({ rotulo: "Encerrar", titulo: "Encerrar acordo?", rpc: "mudar_status_acordo", args: { p_acordo: x.id, p_status: "encerrado" }, ok: "Acordo encerrado.", aoFim }),
              botaoComMotivo({ rotulo: "Quebrado", titulo: "Marcar acordo como quebrado?", texto: "Registra que o outro clã não cumpriu.", rpc: "mudar_status_acordo", args: { p_acordo: x.id, p_status: "quebrado" }, ok: "Acordo marcado como quebrado.", aoFim }),
            ] : null))))) : h("p", { class: "fraco" }, "Nenhum acordo registrado.");
      })(),
      g && a.status !== "encerrada" ? formAcordo(a, aoFim) : null,
      g && a.status !== "encerrada" ? h("div", { class: "acoes" },
        a.status === "ativa" ? botaoComMotivo({ rotulo: "Suspender", titulo: `Suspender aliança com ${a.nome_cla}?`, rpc: "mudar_status_alianca", args: { p_alianca: a.id, p_status: "suspensa" }, ok: "Aliança suspensa.", aoFim }) : botaoComMotivo({ rotulo: "Reativar", titulo: "Reativar aliança?", rpc: "mudar_status_alianca", args: { p_alianca: a.id, p_status: "ativa" }, ok: "Aliança reativada.", aoFim }),
        botaoComMotivo({ rotulo: "Encerrar aliança", titulo: `Encerrar aliança com ${a.nome_cla}?`, texto: "Encerrada não volta: para reatar, registra de novo.", rpc: "mudar_status_alianca", args: { p_alianca: a.id, p_status: "encerrada" }, ok: "Aliança encerrada.", aoFim })) : null)))));
  });
}

function formAlianca(aoFim) {
  const nome = h("input", { type: "text", name: "nome_cla", maxlength: "60", autocomplete: "off" });
  const tag = h("input", { type: "text", name: "tag", maxlength: "12", autocomplete: "off" });
  const contato = h("input", { type: "text", name: "contato", maxlength: "120", autocomplete: "off", placeholder: "Quem falar no jogo…" });
  const obs = h("input", { type: "text", name: "obs", maxlength: "500", autocomplete: "off" });
  const salvar = h("button", { type: "submit", class: "botao botao-cheio" }, "Registrar aliança");
  return h("details", { class: "recolher" }, h("summary", null, "Registrar aliança"), h("div", null, h("form", { class: "form", novalidate: true, onsubmit: async (ev) => {
    ev.preventDefault();
    marcarErro(nome, null);
    if (!nome.value.trim()) { marcarErro(nome, "Digita o nome do clã."); nome.focus(); return; }
    await ocupado(salvar, async () => {
      try { await api.rpc("registrar_alianca", { p_nome_cla: nome.value.trim(), p_tag: tag.value.trim() || null, p_contato: contato.value.trim() || null, p_obs: obs.value.trim() || null }); avisar("Aliança registrada."); aoFim(); }
      catch (e) { falhou(e); }
    });
  } }, h("div", { class: "grade-2" }, campo("Clã", nome), campo("Tag", tag)), campo("Contato", contato), campo("Observação", obs), salvar)));
}

function formAcordo(a, aoFim) {
  const texto = h("textarea", { name: "texto", maxlength: "2000", rows: "3", autocomplete: "off", placeholder: "Ex.: não atacar base um do outro até o wipe…" });
  const ini = h("input", { type: "date", name: "inicio", value: hojeISO() });
  const fim = h("input", { type: "date", name: "fim" });
  const salvar = h("button", { type: "submit", class: "botao botao-fantasma botao-cheio" }, "Registrar acordo");
  return h("details", { class: "recolher" }, h("summary", null, "Novo acordo"), h("div", null, h("form", { class: "form", novalidate: true, onsubmit: async (ev) => {
    ev.preventDefault();
    marcarErro(texto, null);
    if (!texto.value.trim()) { marcarErro(texto, "Escreve o que foi combinado."); texto.focus(); return; }
    await ocupado(salvar, async () => {
      try { await api.rpc("registrar_acordo", { p_alianca: a.id, p_texto: texto.value.trim(), p_inicio: ini.value, p_fim: fim.value || null }); avisar("Acordo registrado."); aoFim(); }
      catch (e) { falhou(e); }
    });
  } }, campo("O que foi combinado", texto), h("div", { class: "grade-2" }, campo("Começa", ini), campo("Termina (opcional)", fim)), salvar)));
}
