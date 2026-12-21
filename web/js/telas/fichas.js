// Fichas do clã: lista (membros_publico), detalhe com carteirinha, histórico de nicks e edição (editar_ficha).
import * as api from "../api.js";
import { h, avatar, tela, comEstados, vazio, campo, selecao, ocupado, avisar, falhou, seloStatus, dataHora, STATUS_FICHA, limpar, marcarErro } from "../ui.js";
import { carteirinha } from "./_comum.js";

export async function render(main, ctx, param) {
  if (param) return detalhe(main, ctx, param);
  const { raiz, corpo } = tela("Fichas do clã");
  main.appendChild(raiz);
  const busca = h("input", { type: "search", name: "busca", autocomplete: "off", placeholder: "Busca por nick…", spellcheck: "false" });
  const filtro = selecao([["", "Atuais"], ["ativo", "Ativos"], ["em_teste", "Em teste"], ["aguardando", "Aguardando"], ["saiu", "Saíram"]], "", { name: "status" });
  const area = h("div");
  corpo.append(h("div", { class: "grade-2" }, campo("Buscar", busca), campo("Status", filtro)), area);
  let todos = [];
  const desenhar = () => {
    limpar(area);
    const t = busca.value.trim().toLowerCase();
    const lista = todos.filter((m) => (filtro.value ? m.status === filtro.value : m.status !== "saiu") && (!t || m.nick.toLowerCase().includes(t)));
    area.appendChild(h("p", { class: "fraco pequeno", "aria-live": "polite" }, `${lista.length} ficha${lista.length === 1 ? "" : "s"}`));
    if (!lista.length) { area.appendChild(vazio("Nenhuma ficha aqui", t ? "Tenta outro nick." : "Troca o filtro de status.", null, "fichas")); return; }
    area.appendChild(h("ul", { class: "lista" }, lista.map((m) => h("li", null,
      h("a", { class: "linha com-avatar", href: `#fichas/${m.id}` }, avatar(m.nick),
        h("div", { class: "linha-principal" },
          h("div", { class: "linha-titulo", translate: "no" }, m.nick),
          h("div", { class: "linha-sub" }, [m.patente || "Sem patente", m.grupo, m.id_oxide ? `ID ${m.id_oxide}` : null].filter(Boolean).join(" · "))),
        h("span", { class: "linha-lado" }, seloStatus(m.status)))))));
  };
  busca.addEventListener("input", desenhar);
  filtro.addEventListener("change", desenhar);
  comEstados(area, () => api.ler("membros_publico", { select: "*", ordem: [["patente_ordem", true], ["nick", true]] }), (d) => { todos = d || []; desenhar(); });
}

async function detalhe(main, ctx, id) {
  const { raiz, corpo } = tela("Ficha");
  main.appendChild(raiz);
  corpo.prepend(h("p", null, h("a", { href: "#fichas" }, "Voltar para as fichas")));
  const area = h("div");
  corpo.appendChild(area);
  const carregar = async () => {
    const [m, nicks, patentes, privado] = await Promise.all([
      api.ler("membros_publico", { select: "*", filtros: [["id", "eq", id]], um: true }),
      api.ler("membros_nicks", { select: "nick, desde", filtros: [["membro_id", "eq", id]], ordem: [["desde", false]] }).catch(() => []),
      ctx.pode("membros_patentes") ? api.ler("patentes", { select: "id, nome, ordem, lider_supremo, ativa", ordem: [["ordem", true]] }) : Promise.resolve([]),
      ctx.pode("dados_sensiveis_ver") ? api.ler("membros", { select: "idade", filtros: [["id", "eq", id]], um: true }).catch(() => null) : Promise.resolve(null),
    ]);
    if (m && privado) m.idade = privado.idade;
    return { m, nicks, patentes };
  };
  comEstados(area, carregar, ({ m, nicks, patentes }) => {
    if (!m) { area.appendChild(vazio("Ficha não encontrada", "Pode ser que sua patente não veja essa ficha.")); return; }
    area.appendChild(carteirinha(m, ctx));
    area.appendChild(h("section", { class: "secao" },
      h("h2", null, "Nicks usados"),
      nicks.length
        ? h("ul", { class: "lista" }, nicks.map((n, i) => h("li", null, h("div", { class: "linha" },
            h("div", { class: "linha-principal" }, h("div", { class: "linha-titulo", translate: "no" }, n.nick)),
            h("span", { class: "linha-lado fraco pequeno" }, i === 0 ? "Atual" : `desde ${dataHora(n.desde)}`)))))
        : h("p", { class: "fraco" }, "Sem troca de nick registrada.")));
    const ehEu = m.id === ctx.membro?.id;
    if (!m.lider_supremo && !ehEu && ctx.pode("membros_gerenciar", "membros_patentes")) area.appendChild(formEditar(ctx, m, patentes));
    else if (m.lider_supremo && !ehEu) area.appendChild(h("p", { class: "fraco" }, "A ficha do líder supremo não pode ser alterada por ninguém."));
    else if (ehEu) area.appendChild(h("p", { class: "fraco" }, "Você não muda a própria patente nem o próprio status. Pede para outro oficial."));
  });
}

function formEditar(ctx, m, patentes) {
  const gerencia = ctx.pode("membros_gerenciar");
  const nick = h("input", { type: "text", name: "nick", value: m.nick, maxlength: "40", autocomplete: "off", spellcheck: "false", disabled: !gerencia });
  const status = selecao(Object.entries(STATUS_FICHA), m.status, { name: "status", disabled: !gerencia });
  const grupo = h("input", { type: "text", name: "grupo", value: m.grupo || "", maxlength: "20", autocomplete: "off", placeholder: "elite, casual…", disabled: !gerencia, list: "grupos-sugeridos" });
  const idade = h("input", { type: "number", name: "idade", inputmode: "numeric", min: "8", max: "99", value: m.idade ?? "", disabled: !gerencia || !ctx.pode("dados_sensiveis_ver") });
  const patente = ctx.pode("membros_patentes")
    ? selecao(patentes.filter((p) => !p.lider_supremo && p.ativa !== false).map((p) => [p.id, p.nome]), m.patente_id, { name: "patente" })
    : null;
  const salvar = h("button", { type: "submit", class: "botao botao-cheio" }, "Salvar ficha");
  const form = h("form", { class: "form bloco", novalidate: true, oninput: () => { ctx.sujo = true; }, onsubmit: async (ev) => {
    ev.preventDefault();
    marcarErro(nick, null); marcarErro(idade, null);
    if (nick.value.trim().length < 2) { marcarErro(nick, "Digita o nick."); nick.focus(); return; }
    if (idade.value && (idade.value < 8 || idade.value > 99)) { marcarErro(idade, "Idade entre 8 e 99."); idade.focus(); return; }
    const args = {
      p_membro: m.id,
      p_nick: gerencia && nick.value.trim() !== m.nick ? nick.value.trim() : null,
      p_status: gerencia && status.value !== m.status ? status.value : null,
      p_grupo: gerencia && grupo.value.trim() && grupo.value.trim() !== m.grupo ? grupo.value.trim() : null,
      p_idade: gerencia && idade.value && Number(idade.value) !== m.idade ? Number(idade.value) : null,
      p_patente: patente && patente.value !== m.patente_id ? patente.value : null,
      p_alt_de: null,
    };
    if (Object.entries(args).every(([k, v]) => k === "p_membro" || v === null)) { avisar("Nada mudou."); return; }
    await ocupado(salvar, async () => {
      try {
        await api.rpc("editar_ficha", args);
        ctx.sujo = false;
        avisar("Ficha salva. A mudança fica no histórico.");
        ctx.ir(`fichas/${m.id}`);
      } catch (e) { falhou(e); }
    });
  } },
    h("h2", null, "Editar ficha"),
    campo("Nick", nick, "Trocar o nick guarda o antigo no histórico."),
    h("div", { class: "grade-2" }, campo("Status", status), campo("Grupo", grupo)),
    h("datalist", { id: "grupos-sugeridos" }, h("option", { value: "elite" }), h("option", { value: "casual" })),
    patente ? campo("Patente", patente) : null,
    ctx.pode("dados_sensiveis_ver") ? campo("Idade (opcional, só liderança vê)", idade) : null,
    salvar);
  return form;
}
