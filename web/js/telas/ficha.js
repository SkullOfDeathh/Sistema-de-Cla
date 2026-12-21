// Minha ficha: carteirinha + avisar ausência + carteirinhas do clã.
import * as api from "../api.js";
import { h, tela, comEstados, vazio, campo, ocupado, avisar, falhou, marcarErro, hojeISO, data, dataLonga } from "../ui.js";
import { carteirinha } from "./_comum.js";

export async function render(main, ctx) {
  const { raiz, corpo } = tela("Minha ficha", "Sua ficha segue seu ID no Oxide: o nick pode mudar, a ficha não.");
  main.appendChild(raiz);
  const area = h("div");
  corpo.append(area, formAusencia(ctx));
  comEstados(area, () => api.ler("membros_publico", { select: "*", filtros: [["id", "eq", ctx.membro.id]], um: true }), (m) => {
    if (!m) { area.appendChild(vazio("Ficha não encontrada", "Fala com a liderança.")); return; }
    area.appendChild(carteirinha(m, ctx));
    if (ctx.pode("membros_ver", "membros_gerenciar")) area.appendChild(h("a", { class: "botao botao-fantasma botao-cheio", href: "#fichas" }, "Ver as fichas do clã"));
  });
}

function formAusencia(ctx) {
  const de = h("input", { type: "date", name: "de", value: hojeISO(), required: true });
  const ate = h("input", { type: "date", name: "ate", required: true, min: hojeISO() });
  const motivo = h("input", { type: "text", name: "motivo", maxlength: "120", autocomplete: "off", placeholder: "Ex.: viagem, prova, sem internet…" });
  const enviar = h("button", { type: "submit", class: "botao botao-fantasma botao-cheio" }, "Avisar ausência");
  [de, ate, motivo].forEach((i) => i.addEventListener("input", () => { ctx.sujo = true; }));
  const form = h("form", { class: "form", novalidate: true, onsubmit: async (ev) => {
    ev.preventDefault();
    marcarErro(ate, null);
    if (!ate.value || ate.value < de.value) { marcarErro(ate, "Escolhe até quando (igual ou depois do início)."); ate.focus(); return; }
    await ocupado(enviar, async () => {
      try {
        await api.rpc("avisar_ausencia", { p_de: de.value, p_ate: ate.value, p_motivo: motivo.value.trim() || null });
        ctx.sujo = false;
        avisar(`Ausência avisada de ${data(de.value)} até ${data(ate.value)}. Seu status fica pausado.`);
        form.reset();
        de.value = hojeISO();
      } catch (e) { falhou(e); }
    }, "Avisando…");
  } },
    h("div", { class: "grade-2" }, campo("De", de), campo("Até", ate)),
    campo("Motivo (opcional)", motivo),
    enviar);
  return h("details", { class: "recolher" },
    h("summary", null, "Vai ficar fora? Avisa a ausência"),
    h("div", { class: "form" },
      h("p", { class: "fraco" }, `Enquanto a ausência valer, você não cai para "em risco" nem "inativo". Hoje: ${dataLonga(hojeISO())}.`),
      form));
}
