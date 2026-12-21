-- ============================================================
-- 0029 — PENDÊNCIAS DOS MÓDULOS (para a fila do líder)
-- pendencias_modulos(): itens pendentes dos módulos 0010–0020 que o usuário logado
-- pode decidir agora (respeita módulo ligado, permissão e "quem lançou não decide").
-- fila_lider() (farm, 0002+) deve fazer UNION com esta função; o front também pode chamá-la direto.
-- ============================================================

create or replace function public.pendencias_modulos()
returns table(area text, ref_id uuid, titulo text, detalhe text, membro_id uuid, nick text, criado_em timestamptz)
language plpgsql stable security definer set search_path = public as $$
#variable_conflict use_column
declare v_cla uuid := public.meu_cla(); v_eu uuid := public.meu_membro();
begin
  if v_cla is null or not public.sou_membro() then return; end if;

  if public.modulo_ligado('cofre') and public.tem_permissao('cofre_aprovar') then
    return query
    select 'cofre_movimento'::text, m.id,
           (case m.tipo when 'retirada' then 'Retirada: ' else 'Depósito: ' end) || m.qtd || ' ' || m.item,
           m.motivo, m.membro_id, mb.nick, m.criado_em
      from public.cofre_movimentos m join public.membros mb on mb.id = m.membro_id
     where m.cla_id = v_cla and m.status = 'pendente' and m.membro_id <> v_eu;
    return query
    select 'pedido_craft'::text, c.id, 'Craft: ' || c.qtd || ' ' || c.item, c.motivo, c.membro_id, mb.nick, c.criado_em
      from public.pedidos_craft c join public.membros mb on mb.id = c.membro_id
     where c.cla_id = v_cla and c.status = 'aberto';
  end if;

  if public.modulo_ligado('loot') and public.tem_permissao('loot_aprovar') then
    return query
    select 'loot'::text, r.id, 'Loot: ' || r.alvo || ' (' || to_char(r.data,'DD/MM') || ')', r.obs, r.membro_id, mb.nick, r.criado_em
      from public.raids_loot r
      join public.membros mb on mb.id = r.membro_id
     where r.cla_id = v_cla and r.status = 'pendente' and r.membro_id <> v_eu;
  end if;

  if public.modulo_ligado('upkeep') and public.tem_permissao('upkeep_gerenciar') then
    return query
    select 'upkeep'::text, u.id, 'Upkeep: ' || u.qtd || ' ' || um.recurso, u.obs, u.membro_id, mb.nick, u.criado_em
      from public.upkeep_contribuicoes u
      join public.upkeep_metas um on um.id = u.meta_id
      join public.membros mb on mb.id = u.membro_id
     where u.cla_id = v_cla and u.status = 'pendente' and u.membro_id <> v_eu;
  end if;

  if public.modulo_ligado('recrutamento') and public.tem_permissao('recrutamento_gerenciar') then
    return query
    select 'candidatura'::text, c.id, 'Candidatura: ' || c.nick, c.mensagem, null::uuid, c.nick, c.criado_em
      from public.candidaturas c
     where c.cla_id = v_cla and c.status in ('nova','em_analise');
  end if;
end $$;

-- ---------- EXECUÇÃO ----------
revoke execute on all functions in schema public from public, anon;
grant execute on function public.pendencias_modulos() to authenticated;
do $$ begin
  if to_regprocedure('public.candidatar(text,text,text,text,text,uuid)') is not null then
    grant execute on function public.candidatar(text,text,text,text,text,uuid) to anon; end if;
  if to_regprocedure('public.vagas_abertas(text)') is not null then
    grant execute on function public.vagas_abertas(text) to anon; end if;
end $$;
