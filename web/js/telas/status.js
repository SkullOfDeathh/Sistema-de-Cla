// Status dos membros (ativo / em risco / inativo / ausência avisada) + textos de cobrança prontos.
import * as api from "../api.js";
import { h, avatar, tela, comEstados, vazio, seloStatus, STATUS_ATIVIDADE, dataLonga, relativo, ocupado, falhou, copiar, confirmar } from "../ui.js";

const ORDEM = ["inativo", "risco", "ausente", "ativo"];

export async function render(main, ctx) {
  const dr = ctx.cla.config?.dias_risco ?? 3, di = ctx.cla.config?.dias_inativo ?? 7;
  const { raiz, corpo } = tela("Status dos membros", `Sem entrega aprovada há ${dr} dias: em risco. Há ${di}: inativo. Ausência avisada pausa a conta.`);
  main.appendChild(raiz);
  const area = h("div");
  const virada = h("div");
  corpo.append(area, h("details", { class: "recolher", ontoggle: (ev) => {
    if (ev.currentTarget.open && !virada.dataset.ok) {
      virada.dataset.ok = "1";
      comEstados(virada, () => api.rpc("virada_semana_checklist"), (itens) => {
        virada.appendChild(itens?.length ? h("ul", { class: "lista" }, itens.map((i) => h("li", null, h("div", { class: "linha" },
          h("div", { class: "linha-principal" }, h("div", { class: "linha-titulo" }, i.item), i.detalhe || i.qtd ? h("div", { class: "linha-sub" }, [i.qtd ? `${i.qtd} item(ns)` : null, i.detalhe].filter(Boolean).join(" · ")) : null),
          h("span", { class: `selo ${i.ok ? "selo-ok" : "selo-alerta"}` }, i.ok ? "Feito" : "Falta"))))) : vazio("Nada para checar", null));
      });
    }
  } }, h("summary", null, "Checklist da virada de semana"), virada));
  comEstados(area, () => api.rpc("status_membros"), (lista) => {
    lista = (lista || []).map((x) => ({ ...x, status: x.status || x.situacao || "ativo" }));
    if (!lista.length) { area.appendChild(vazio("Nenhum membro ativo", "Quando entrar gente, o status aparece aqui.")); return; }
    const cobrar = lista.filter((x) => x.status === "risco" || x.status === "inativo");
    if (cobrar.length) {
      area.appendChild(h("div", { class: "bloco bloco-alerta" },
        h("p", null, h("strong", null, `${cobrar.length} membro${cobrar.length === 1 ? "" : "s"} para cobrar`)),
        h("button", { type: "button", class: "botao botao-fantasma botao-cheio", onclick: (ev) => ocupado(ev.currentTarget, async () => {
          try {
            const textos = await Promise.all(cobrar.map((m) => api.rpc("texto_cobranca", { p_membro: m.membro_id })));
            await mostrarTexto("Cobrança de todos", textos.map(textoDe).join("\n\n"));
          } catch (e) { falhou(e); }
        }, "Montando…") }, "Copiar cobrança de todos")));
    }
    for (const st of ORDEM) {
      const grupo = lista.filter((x) => x.status === st);
      if (!grupo.length) continue;
      area.appendChild(h("section", { class: "secao" },
        h("h2", null, `${STATUS_ATIVIDADE[st] || st} (${grupo.length})`),
        h("ul", { class: "lista" }, grupo.map((m) => h("li", null, h("div", { class: "linha com-avatar" }, avatar(m.nick),
          h("div", { class: "linha-principal" },
            h("div", { class: "linha-titulo", translate: "no" }, m.nick),
            h("div", { class: "linha-sub" }, m.ausente_ate ? `Ausente até ${dataLonga(m.ausente_ate)}${m.ausencia_motivo ? ` · ${m.ausencia_motivo}` : ""}` : m.ultima_entrega ? `Última entrega aprovada ${m.dias_sem_entrega === 0 ? "hoje" : m.dias_sem_entrega != null ? `há ${m.dias_sem_entrega} dia${m.dias_sem_entrega === 1 ? "" : "s"}` : `em ${dataLonga(m.ultima_entrega)}`}` : "Nenhuma entrega aprovada")),
          h("div", { class: "linha-lado acoes" }, seloStatus(st, STATUS_ATIVIDADE),
            st === "risco" || st === "inativo" ? h("button", { type: "button", class: "botao botao-fantasma botao-pequeno", "aria-label": `Texto de cobrança para ${m.nick}`, onclick: (ev) => ocupado(ev.currentTarget, async () => {
              try { await mostrarTexto(`Cobrança: ${m.nick}`, textoDe(await api.rpc("texto_cobranca", { p_membro: m.membro_id }))); }
              catch (e) { falhou(e); }
            }, "…") }, "Cobrar") : null)))))));
    }
  });
}

function textoDe(r) {
  if (typeof r === "string") return r;
  if (Array.isArray(r)) return textoDe(r[0]);
  return r?.texto || r?.texto_cobranca || "";
}

async function mostrarTexto(titulo, texto) {
  const ok = await confirmar({ titulo, texto: "Confere antes de mandar no grupo:", sim: "Copiar texto", extra: h("p", { class: "texto-pronto" }, texto) });
  if (ok) await copiar(texto, "Texto copiado. Cola no grupo do clã.");
}
