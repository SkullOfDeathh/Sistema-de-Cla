// Patentes e permissões (salvar_permissoes_patente). Líder supremo tem tudo e não se edita.
import * as api from "../api.js";
import { h, tela, comEstados, vazio, ocupado, avisar, falhou, confirmar } from "../ui.js";

const MODULOS = { membros: "Membros", patentes: "Patentes", farm: "Farm", cofre: "Cofre", loot: "Loot", calendario: "Calendário", wipe: "Wipe", defesa: "Defesa", battle: "Clan Battle", aliancas: "Alianças", upkeep: "Upkeep", sucessao: "Sucessão", recrutamento: "Recrutamento", blacklist: "Blacklist", config: "Configuração" };

export async function render(main, ctx) {
  const { raiz, corpo } = tela("Patentes e permissões", "Escolhe o que cada patente pode fazer. O servidor confere de novo em toda ação.");
  main.appendChild(raiz);
  const area = h("div");
  corpo.appendChild(area);
  comEstados(area, async () => {
    const [patentes, catalogo, pp] = await Promise.all([
      api.ler("patentes", { select: "id, nome, ordem, lider_supremo, ativa", ordem: [["ordem", true]] }),
      api.ler("permissoes", { select: "chave, modulo, descricao", ordem: [["modulo", true], ["chave", true]] }),
      api.ler("patente_permissoes", { select: "patente_id, permissao" }),
    ]);
    return { patentes, catalogo, pp };
  }, ({ patentes, catalogo, pp }) => {
    if (!patentes.length) { area.appendChild(vazio("Nenhuma patente", "O clã ainda não tem patentes cadastradas.")); return; }
    const lista = h("div");
    for (const p of patentes) {
      const atuais = new Set(pp.filter((x) => x.patente_id === p.id).map((x) => x.permissao));
      lista.appendChild(blocoPatente(ctx, p, catalogo, atuais));
    }
    area.appendChild(lista);
  });
}

function blocoPatente(ctx, p, catalogo, atuais) {
  const resumo = p.lider_supremo ? "Todas as permissões" : `${atuais.size} permiss${atuais.size === 1 ? "ão" : "ões"}`;
  const det = h("details", { class: "recolher" }, h("summary", null, h("span", null, `${p.ordem}. ${p.nome}`, h("span", { class: "fraco pequeno" }, ` · ${resumo}${p.ativa === false ? " · desativada" : ""}`))));
  if (p.lider_supremo) {
    det.appendChild(h("div", null, h("p", { class: "fraco" }, "A patente do líder supremo tem todas as permissões e não pode ser alterada.")));
    return det;
  }
  const caixas = [];
  const grupos = {};
  for (const c of catalogo) (grupos[c.modulo] ||= []).push(c);
  const form = h("form", { class: "form", oninput: () => { ctx.sujo = true; } });
  for (const [mod, perms] of Object.entries(grupos)) {
    const fs = h("fieldset", { class: "secao", style: null }, h("legend", { class: "menu-grupo" }, MODULOS[mod] || mod));
    fs.classList.add("sem-borda");
    for (const c of perms) {
      const cb = h("input", { type: "checkbox", name: "perm", value: c.chave, checked: atuais.has(c.chave) });
      caixas.push(cb);
      fs.appendChild(h("label", { class: "marcador" }, cb, h("span", null, c.descricao)));
    }
    form.appendChild(fs);
  }
  const salvar = h("button", { type: "submit", class: "botao botao-cheio" }, `Salvar ${p.nome}`);
  form.appendChild(salvar);
  form.addEventListener("submit", async (ev) => {
    ev.preventDefault();
    const novas = caixas.filter((c) => c.checked).map((c) => c.value);
    const tirou = [...atuais].filter((x) => !novas.includes(x));
    if (tirou.length && !(await confirmar({ titulo: `Tirar ${tirou.length} permissão(ões) de ${p.nome}?`, texto: "Quem tem essa patente perde o acesso na hora.", sim: "Salvar mesmo assim", perigo: true }))) return;
    await ocupado(salvar, async () => {
      try {
        await api.rpc("salvar_permissoes_patente", { p_patente: p.id, p_permissoes: novas });
        atuais.clear(); novas.forEach((n) => atuais.add(n));
        ctx.sujo = false;
        det.querySelector("summary .fraco").textContent = ` · ${novas.length} permiss${novas.length === 1 ? "ão" : "ões"}`;
        avisar(`Permissões de ${p.nome} salvas.`);
      } catch (e) { falhou(e); }
    });
  });
  det.appendChild(h("div", null, form));
  return det;
}
