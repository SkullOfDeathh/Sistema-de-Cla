-- ============================================================
-- 0008 — FILA DO LÍDER
-- fila_lider() = UNION ALL de todas as funções public.pendencias_*() com o formato padrão,
-- em ordem de chegada (criado_em). O núcleo entra com pendencias_farm() (pedidos de entrada + entregas);
-- os módulos entram com pendencias_modulos() (0029); outros módulos/central podem somar a sua
-- (ver PLANO, seção "Extensão da fila_lider"). Cada pendencias_*() filtra sozinha por clã, módulo,
-- permissão e "quem lançou não decide" — fila_lider só junta.
-- ============================================================

-- ---------- pendências do núcleo ----------
create or replace function public.pendencias_farm()
returns table(area text, ref_id uuid, titulo text, detalhe text, membro_id uuid, nick text, criado_em timestamptz)
language plpgsql stable security definer set search_path = public as $$
#variable_conflict use_column
declare v_cla uuid := public.meu_cla(); v_eu uuid := public.meu_membro(); v_supremo boolean;
begin
  if v_cla is null or not public.sou_membro() then return; end if;
  select lider_supremo into v_supremo from public.membros where id = v_eu;

  if public.tem_permissao('aprovacoes_membros') then
    return query
    select 'promocao'::text, p.id, 'Entrada: ' || p.nick,
           'ID ' || p.id_oxide || ' · validação: ' || p.validacao, null::uuid, p.nick, p.criado_em
      from public.pedidos_promocao p
     where p.cla_id = v_cla and p.status = 'aberto';
  end if;

  if public.tem_permissao('farm_aprovar_entregas') then
    return query
    select 'entrega'::text, e.id,
           'Entrega: ' || (select string_agg((i->>'qtd') || ' ' || r.nome, ' + ' order by r.ordem)
                             from jsonb_array_elements(e.itens) i join public.recursos r on r.id = (i->>'recurso_id')::uuid),
           concat_ws(' · ',
             case when e.print_repetido then '⚠ print repetido' end,
             case when e.print_path is null then 'sem print' end,
             case when e.corrige_id is not null then 'correção' end,
             to_char(e.data, 'DD/MM')),
           e.membro_id, m.nick, e.criado_em
      from public.entregas e join public.membros m on m.id = e.membro_id
     where e.cla_id = v_cla and e.status = 'pendente'
       and (e.membro_id <> v_eu or coalesce(v_supremo, false));
  end if;
end $$;

-- ---------- fila do líder (junta todas as pendencias_*) ----------
-- Só entram funções: em public, nome pendencias_*, sem argumentos, SECURITY DEFINER, do mesmo dono desta
-- função e com o retorno exatamente igual ao de pendencias_farm(). As outras são ignoradas.
create or replace function public.fila_lider()
returns table(area text, ref_id uuid, titulo text, detalhe text, membro_id uuid, nick text, criado_em timestamptz)
language plpgsql stable security definer set search_path = public as $$
declare v_sql text;
begin
  if public.meu_cla() is null or not public.sou_membro() then return; end if;
  select string_agg(format('select * from public.%I()', p.proname), ' union all ' order by p.proname)
    into v_sql
    from pg_proc p
   where p.pronamespace = 'public'::regnamespace
     and p.proname like 'pendencias\_%'
     and p.pronargs = 0 and p.prosecdef and p.prokind = 'f'
     and p.proowner = (select proowner from pg_proc where oid = 'public.fila_lider()'::regprocedure)
     and pg_get_function_result(p.oid) = pg_get_function_result('public.pendencias_farm()'::regprocedure);
  return query execute 'select * from (' || v_sql || ') f order by f.criado_em, f.area';
end $$;

-- ---------- EXECUÇÃO ----------
revoke execute on function public.pendencias_farm(), public.fila_lider() from public, anon, authenticated;
grant execute on function public.pendencias_farm(), public.fila_lider() to authenticated;
