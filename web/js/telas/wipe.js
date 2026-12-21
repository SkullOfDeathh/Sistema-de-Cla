// Wipe: datas por servidor, quem volta, funções do início.
import * as api from "../api.js";
import { h, tela, comEstados, vazio, campo, ocupado, avisar, falhou, marcarErro, dataHora, selecao } from "../ui.js";
import { botaoComMotivo, botaoAcao, membrosAtivos, mapaNicks, paraISO, localAgora } from "./_comum.js";

const RESP = [["volto", "Volto"], ["talvez", "Talvez"], ["nao_volto", "Não volto"]];

export async function render(main, ctx) {
  const { raiz, corpo } = tela("Wipe", "Confirma se volta no próximo wipe e vê sua função no início.");
  main.appendChild(raiz);
  const area = h("div");
  corpo.appendChild(area);
  const aoFim = () => ctx.ir("wipe");
  comEstados(area, async () => {
    const [wipes, conf, funcoes, membros] = await Promise.all([
      api.ler("wipes", { select: "*", ordem: [["quando", false]], limite: 10 }),
      api.ler("wipes_confirmacoes", { select: "*" }),
      api.ler("funcoes_wipe", { select: "*", filtros: [["ativa", "eq", true]] }),
      membrosAtivos(),
    ]);
    return { wipes, conf, funcoes, membros };
  }, ({ wipes, conf, funcoes, membros }) => {
    const nick = mapaNicks(membros);
    if (ctx.pode("wipe_gerenciar")) area.appendChild(formWipe(ctx, aoFim));
    if (!wipes.length) { area.appendChild(vazio("Nenhum wipe marcado", "Quando a liderança marcar a data, aparece aqui.")); return; }
    area.appendChild(h("ul", { class: "lista" }, wipes.map((w) => {
      const cs = conf.filter((c) => c.wipe_id === w.id);
      const minha = cs.find((c) => c.membro_id === ctx.membro?.id)?.resposta;
      const fs = funcoes.filter((f) => f.wipe_id === w.id);
      const futuro = w.quando >= new Date().toISOString();
      return h("li", null, h("article", { class: "secao pedido" },
        h("div", { class: "secao-titulo" }, h("h3", null, `Servidor ${w.servidor}`), h("small", null, dataHora(w.quando))),
        w.cancelado ? h("p", null, h("span", { class: "selo selo-perigo" }, "Cancelado"), w.motivo_cancelamento ? ` ${w.motivo_cancelamento}` : "") : null,
        w.obs ? h("p", { class: "fraco" }, w.obs) : null,
        h("p", { class: "fraco pequeno" }, RESP.map(([v, r]) => `${cs.filter((c) => c.resposta === v).length} ${r.toLowerCase()}`).join(" · ")),
        !w.cancelado && futuro ? h("div", { class: "segmentos", role: "group", "aria-label": "Você volta neste wipe?" }, RESP.map(([v, r]) => h("button", { type: "button", "aria-pressed": String(minha === v), onclick: (ev) => ocupado(ev.currentTarget, async () => {
          try { await api.rpc("confirmar_volta_wipe", { p_wipe: w.id, p_resposta: v, p_obs: null }); avisar(`Resposta salva: ${r}.`); aoFim(); } catch (e) { falhou(e); }
        }, "…") }, r))) : null,
        h("h4", null, "Funções no início"),
        fs.length ? h("ul", { class: "lista" }, fs.map((f) => h("li", null, h("div", { class: "linha" },
          h("div", { class: "linha-principal" }, h("div", { class: "linha-titulo" }, f.funcao), h("div", { class: "linha-sub" }, nick(f.membro_id), f.obs ? ` · ${f.obs}` : "")),
          ctx.pode("wipe_gerenciar") ? botaoAcao({ rotulo: "Encerrar", rpc: "encerrar_funcao_wipe", args: { p_funcao: f.id, p_motivo: null }, ok: "Função encerrada.", aoFim }) : null)))) : h("p", { class: "fraco" }, "Nenhuma função definida."),
        ctx.pode("wipe_gerenciar") && !w.cancelado ? formFuncao(ctx, w, membros, aoFim) : null,
        ctx.pode("wipe_gerenciar") && !w.cancelado && futuro ? botaoComMotivo({ rotulo: "Cancelar wipe", titulo: "Cancelar este wipe?", rpc: "cancelar_wipe", args: { p_wipe: w.id }, ok: "Wipe cancelado.", aoFim }) : null));
    })));
  });
}

function formFuncao(ctx, w, membros, aoFim) {
  const quem = selecao(membros.map((m) => [m.id, m.nick]), "", { name: "membro" });
  const funcao = h("input", { type: "text", name: "funcao", maxlength: "60", autocomplete: "off", placeholder: "Ex.: farm de pedra, construir base…" });
  const salvar = h("button", { type: "submit", class: "botao botao-fantasma botao-cheio" }, "Definir função");
  return h("details", { class: "recolher" }, h("summary", null, "Definir função"), h("div", null, h("form", { class: "form", novalidate: true, onsubmit: async (ev) => {
    ev.preventDefault();
    marcarErro(funcao, null);
    if (!funcao.value.trim()) { marcarErro(funcao, "Digita a função."); funcao.focus(); return; }
    await ocupado(salvar, async () => {
      try { await api.rpc("definir_funcao_wipe", { p_wipe: w.id, p_membro: quem.value, p_funcao: funcao.value.trim(), p_obs: null }); avisar("Função definida."); aoFim(); }
      catch (e) { falhou(e); }
    });
  } }, h("div", { class: "grade-2" }, campo("Membro", quem), campo("Função", funcao)), salvar)));
}

function formWipe(ctx, aoFim) {
  const servidor = h("input", { type: "text", name: "servidor", maxlength: "60", autocomplete: "off", placeholder: "Ex.: BR-2…" });
  const quando = h("input", { type: "datetime-local", name: "quando", value: localAgora(24 * 7) });
  const obs = h("input", { type: "text", name: "obs", maxlength: "500", autocomplete: "off" });
  const criar = h("button", { type: "submit", class: "botao botao-cheio" }, "Marcar wipe");
  return h("details", { class: "recolher" }, h("summary", null, "Marcar wipe"), h("div", null, h("form", { class: "form", novalidate: true, onsubmit: async (ev) => {
    ev.preventDefault();
    marcarErro(servidor, null);
    if (!servidor.value.trim()) { marcarErro(servidor, "Digita o servidor."); servidor.focus(); return; }
    await ocupado(criar, async () => {
      try { await api.rpc("criar_wipe", { p_servidor: servidor.value.trim(), p_quando: paraISO(quando.value), p_obs: obs.value.trim() || null }); avisar("Wipe marcado."); aoFim(); }
      catch (e) { falhou(e); }
    });
  } }, h("div", { class: "grade-2" }, campo("Servidor", servidor), campo("Quando", quando)), campo("Observação (opcional)", obs), criar)));
}
