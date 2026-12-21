// Defesa: escala de plantão, registro de raids feitas/sofridas e presença.
import * as api from "../api.js";
import { h, tela, comEstados, vazio, campo, ocupado, avisar, falhou, marcarErro, dataHora, selecao } from "../ui.js";
import { botaoComMotivo, botaoAcao, membrosAtivos, mapaNicks, campoPrint, avisoPrintRepetido, paraISO, localAgora } from "./_comum.js";

const RES = { vitoria: "Vitória", derrota: "Derrota", parcial: "Parcial", outro: "Outro" };

export async function render(main, ctx) {
  const { raiz, corpo } = tela("Defesa e plantão");
  main.appendChild(raiz);
  const area = h("div");
  corpo.appendChild(area);
  const aoFim = () => ctx.ir("defesa");
  const gerencia = ctx.pode("defesa_gerenciar");
  comEstados(area, async () => {
    const desde = new Date(Date.now() - 864e5).toISOString();
    const [plantoes, raids, presencas, membros] = await Promise.all([
      api.ler("plantoes", { select: "*", filtros: [["fim", "gte", desde]], ordem: [["inicio", true]], limite: 40 }),
      api.ler("raids_registro", { select: "*", ordem: [["quando", false]], limite: 20 }),
      api.ler("presencas", { select: "*", ordem: [["em", false]], limite: 200 }),
      membrosAtivos(),
    ]);
    return { plantoes, raids, presencas, membros };
  }, ({ plantoes, raids, presencas, membros }) => {
    const nick = mapaNicks(membros);
    const presente = (campoId, id, m) => presencas.find((p) => p[campoId] === id && p.membro_id === m);
    area.appendChild(h("section", { class: "secao" }, h("h2", null, "Escala de plantão"),
      plantoes.length ? h("ul", { class: "lista" }, plantoes.map((p) => {
        const pr = presente("plantao_id", p.id, p.membro_id);
        return h("li", null, h("div", { class: "linha" },
          h("div", { class: "linha-principal" },
            h("div", { class: "linha-titulo" }, nick(p.membro_id), p.membro_id === ctx.membro?.id ? h("span", { class: "fraco pequeno" }, " (você)") : null),
            h("div", { class: "linha-sub" }, `${dataHora(p.inicio)} até ${dataHora(p.fim)}${p.obs ? ` · ${p.obs}` : ""}`),
            p.cancelado ? h("div", { class: "linha-sub" }, h("span", { class: "selo selo-perigo" }, "Cancelado")) : null),
          h("div", { class: "linha-lado acoes" },
            pr ? h("span", { class: `selo ${pr.presente ? "selo-ok" : "selo-perigo"}` }, pr.presente ? "Esteve" : "Faltou") : null,
            gerencia && !p.cancelado && !pr ? [
              botaoAcao({ rotulo: "Esteve", rpc: "registrar_presenca_defesa", args: { p_membro: p.membro_id, p_presente: true, p_plantao: p.id, p_raid: null, p_obs: null }, ok: "Presença registrada.", aoFim }),
              botaoAcao({ rotulo: "Faltou", rpc: "registrar_presenca_defesa", args: { p_membro: p.membro_id, p_presente: false, p_plantao: p.id, p_raid: null, p_obs: null }, ok: "Falta registrada.", aoFim }),
            ] : null,
            gerencia && !p.cancelado ? botaoComMotivo({ rotulo: "Cancelar", titulo: "Cancelar plantão?", rpc: "cancelar_plantao", args: { p_plantao: p.id }, ok: "Plantão cancelado.", aoFim }) : null)));
      })) : vazio("Escala vazia", "Nenhum plantão marcado para agora."),
      gerencia ? formPlantao(membros, aoFim) : null));
    area.appendChild(h("section", { class: "secao" }, h("h2", null, "Raids registradas"),
      raids.length ? h("ul", { class: "lista" }, raids.map((r) => h("li", null, h("div", { class: "linha" },
        h("div", { class: "linha-principal" },
          h("div", { class: "linha-titulo" }, `${r.tipo === "feita" ? "Atacamos" : "Fomos atacados por"} ${r.contra}`),
          h("div", { class: "linha-sub" }, `${dataHora(r.quando)}${r.obs ? ` · ${r.obs}` : ""}`),
          r.anulada ? h("div", { class: "linha-sub" }, `Anulada: ${r.motivo_anulacao || ""}`) : null),
        h("div", { class: "linha-lado acoes" }, h("span", { class: `selo ${r.anulada ? "selo-neutro" : r.resultado === "vitoria" ? "selo-ok" : r.resultado === "derrota" ? "selo-perigo" : "selo-alerta"}` }, r.anulada ? "Anulada" : RES[r.resultado] || r.resultado),
          gerencia && !r.anulada ? botaoComMotivo({ rotulo: "Anular", titulo: "Anular registro de raid?", rpc: "anular_raid_defesa", args: { p_raid: r.id }, ok: "Registro anulado.", aoFim }) : null))))) : vazio("Nenhuma raid registrada", "Registra as raids feitas e sofridas para ter histórico."),
      gerencia ? formRaid(ctx, aoFim) : null));
  });
}

function formPlantao(membros, aoFim) {
  const quem = selecao(membros.map((m) => [m.id, m.nick]), "", { name: "membro" });
  const ini = h("input", { type: "datetime-local", name: "inicio", value: localAgora(1) });
  const fim = h("input", { type: "datetime-local", name: "fim", value: localAgora(5) });
  const salvar = h("button", { type: "submit", class: "botao botao-cheio" }, "Marcar plantão");
  return h("details", { class: "recolher" }, h("summary", null, "Marcar plantão"), h("div", null, h("form", { class: "form", novalidate: true, onsubmit: async (ev) => {
    ev.preventDefault();
    marcarErro(fim, null);
    if (fim.value <= ini.value) { marcarErro(fim, "O fim vem depois do início (máx. 24 h)."); fim.focus(); return; }
    await ocupado(salvar, async () => {
      try { await api.rpc("criar_plantao", { p_membro: quem.value, p_inicio: paraISO(ini.value), p_fim: paraISO(fim.value), p_obs: null }); avisar("Plantão marcado."); aoFim(); }
      catch (e) { falhou(e); }
    });
  } }, campo("Quem", quem), h("div", { class: "grade-2" }, campo("Início", ini), campo("Fim", fim)), salvar)));
}

function formRaid(ctx, aoFim) {
  const tipo = selecao([["sofrida", "Fomos atacados"], ["feita", "Atacamos"]], "sofrida", { name: "tipo" });
  const contra = h("input", { type: "text", name: "contra", maxlength: "80", autocomplete: "off", placeholder: "Clã ou jogador…" });
  const quando = h("input", { type: "datetime-local", name: "quando", value: localAgora(0) });
  const resultado = selecao(Object.entries(RES), "vitoria", { name: "resultado" });
  const obs = h("input", { type: "text", name: "obs", maxlength: "500", autocomplete: "off" });
  const print = campoPrint(ctx, { rotulo: "Print (opcional)" });
  const salvar = h("button", { type: "submit", class: "botao botao-cheio" }, "Registrar raid");
  return h("details", { class: "recolher" }, h("summary", null, "Registrar raid"), h("div", null, h("form", { class: "form", novalidate: true, onsubmit: async (ev) => {
    ev.preventDefault();
    marcarErro(contra, null);
    if (!contra.value.trim()) { marcarErro(contra, "Digita contra quem."); contra.focus(); return; }
    await ocupado(salvar, async () => {
      try {
        const p = await print.enviar();
        const r = await api.rpc("registrar_raid_defesa", { p_tipo: tipo.value, p_quando: paraISO(quando.value), p_contra: contra.value.trim(), p_resultado: resultado.value, p_obs: obs.value.trim() || null, p_print_path: p.print_path, p_print_hash: p.print_hash });
        avisoPrintRepetido(r);
        avisar("Raid registrada.");
        aoFim();
      } catch (e) { falhou(e); }
    });
  } }, h("div", { class: "grade-2" }, campo("Tipo", tipo), campo("Resultado", resultado)), h("div", { class: "grade-2" }, campo("Contra", contra), campo("Quando", quando)), campo("Observação (opcional)", obs), print.el, salvar)));
}
