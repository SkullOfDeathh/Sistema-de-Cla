-- ============================================================
-- 0007 — FARM: TEXTO DE COBRANÇA E CHECKLIST DA VIRADA DA SEMANA
-- Só leitura (não grava nada). Liderança do farm (relatorios_ver | membros_gerenciar | farm_aprovar_entregas).
-- ============================================================

-- ---------- RPC: texto pronto para mandar no WhatsApp/Discord (pt-BR, direto) ----------
create or replace function public.texto_cobranca(p_membro uuid)
returns text language plpgsql stable security definer set search_path = public as $$
declare s jsonb; v_linhas text; v_pend bigint; v_cab text; v_prazo text; v_sem_entrega text := '';
begin
  if not public.lideranca_farm() then raise exception 'sem permissão (relatorios_ver)'; end if;
  if not exists (select 1 from public.membros where id = p_membro and cla_id = public.meu_cla() and status <> 'saiu') then
    raise exception 'membro não encontrado';
  end if;
  s := public.situacao_de(p_membro);
  if s->>'status' = 'ausente' then
    return format('%s está ausente até %s. Sem cobrança até lá.', s->>'nick', to_char((s->>'ausente_ate')::date, 'DD/MM'));
  end if;
  if s->>'periodo' = 'diaria' then
    v_cab := format('Meta de hoje (%s):', to_char((s->>'inicio')::date, 'DD/MM'));
    v_prazo := 'Entrega até 23:59 de hoje.';
  else
    v_cab := format('Meta da semana (%s a %s):', to_char((s->>'inicio')::date, 'DD/MM'), to_char((s->>'fim')::date, 'DD/MM'));
    v_prazo := 'Entrega até domingo 23:59.';
  end if;
  if not exists (select 1 from jsonb_array_elements(s->'itens') i where (i->>'meta')::bigint > 0) then
    return format('Fala, %s! Não tem meta definida agora. Fica ligado no grupo.', s->>'nick');
  end if;
  if (s->>'meta_batida')::boolean then
    return format('Fala, %s! %s meta batida. Valeu pelo farm!', s->>'nick', case when s->>'periodo' = 'diaria' then 'Hoje:' else 'Semana:' end);
  end if;
  select string_agg(format('- %s: %s de %s (faltam %s)', i->>'recurso', i->>'feito', i->>'meta', i->>'falta'), E'\n'
                    order by (i->>'falta')::bigint desc),
         sum((i->>'pendente')::bigint)
    into v_linhas, v_pend
    from jsonb_array_elements(s->'itens') i where (i->>'meta')::bigint > 0;
  if s->>'status' in ('risco','inativo') then
    v_sem_entrega := format(E'\nTá %s dias sem entrega aprovada.', s->>'dias_sem_entrega');
  end if;
  return format(E'Fala, %s! %s\n%s%s%s\n%s Se não vai dar, avisa a ausência no app.',
    s->>'nick', v_cab, v_linhas,
    case when coalesce(v_pend,0) > 0 then format(E'\n(%s esperando aprovação; conta quando aprovarem)', v_pend) else '' end,
    v_sem_entrega, v_prazo);
end $$;

-- ---------- RPC: checklist da virada da semana ----------
-- Semana que fecha = semana de ontem (rodando no domingo: a atual; na segunda: a anterior).
-- Linhas: (ordem, chave, item, ok, qtd, detalhe). chave estável para o front.
create or replace function public.virada_semana_checklist()
returns table(ordem int, chave text, item text, ok boolean, qtd int, detalhe text)
language plpgsql stable security definer set search_path = public as $$
declare v_cla uuid := public.meu_cla(); v_de date; v_ate date; v_prox date; v_per text; n int; d text;
begin
  if not public.lideranca_farm() then raise exception 'sem permissão (relatorios_ver)'; end if;
  v_de := public.inicio_semana(public.hoje_br() - 1); v_ate := v_de + 6; v_prox := v_ate + 1;
  v_per := public.periodo_meta_cla(v_cla);

  select count(*) into n from public.entregas e where e.cla_id = v_cla and e.status = 'pendente';
  return query select 1, 'entregas_pendentes'::text, 'Aprovar ou recusar as entregas pendentes'::text, n = 0, n,
    case when n = 0 then 'Nada pendente.' else format('%s entrega(s) esperando decisão.', n) end;

  select count(*) into n from public.entregas e where e.cla_id = v_cla and e.status = 'pendente' and e.print_repetido;
  return query select 2, 'prints_repetidos'::text, 'Conferir prints repetidos'::text, n = 0, n,
    case when n = 0 then 'Nenhum print repetido pendente.' else format('%s entrega(s) com print já usado antes.', n) end;

  select count(*) into n from public.pedidos_promocao p where p.cla_id = v_cla and p.status = 'aberto';
  return query select 3, 'pedidos_promocao'::text, 'Responder pedidos de entrada'::text, n = 0, n,
    case when n = 0 then 'Nenhum pedido aberto.' else format('%s pedido(s) aberto(s).', n) end;

  select count(*), string_agg(m.nick, ', ' order by s.dias_sem_entrega desc) into n, d
    from public.calcular_status(v_cla) s join public.membros m on m.id = s.membro_id where s.status = 'inativo';
  return query select 4, 'inativos'::text, 'Cobrar ou tirar os inativos'::text, n = 0, n, coalesce(d, 'Ninguém inativo.');

  select count(*), string_agg(m.nick, ', ' order by s.dias_sem_entrega desc) into n, d
    from public.calcular_status(v_cla) s join public.membros m on m.id = s.membro_id where s.status = 'risco';
  return query select 5, 'em_risco'::text, 'Mandar cobrança para quem está em risco'::text, n = 0, n, coalesce(d, 'Ninguém em risco.');

  select count(*), string_agg(distinct r.nome, ', ') into n, d
    from public.recursos r where r.cla_id = v_cla and r.ativo
     and exists (select 1 from public.metas m where m.cla_id = v_cla and m.recurso_id = r.id and m.periodo = v_per
                   and m.vigente_desde <= v_prox and m.quantidade > 0);
  return query select 6, 'meta_proxima'::text, 'Conferir a meta da próxima semana'::text, n > 0, n,
    case when n = 0 then 'Nenhuma meta definida. Define antes da virada.' else 'Com meta: ' || d || '.' end;

  select count(*), string_agg(m.nick || ' (' || to_char(a.ate, 'DD/MM') || ')', ', ') into n, d
    from public.ausencias a join public.membros m on m.id = a.membro_id
   where a.cla_id = v_cla and a.status = 'ativa' and a.ate between v_de and v_prox + 6;
  return query select 7, 'ausencias_acabando'::text, 'Ausências que acabam agora'::text, true, n, coalesce(d, 'Nenhuma.');

  select count(*) into n from public.medalhas md where md.cla_id = v_cla and md.status = 'ativa' and md.ref between v_de and v_ate;
  return query select 8, 'destaques'::text, 'Dar os destaques da semana'::text, n > 0, n,
    coalesce((select 'Maior entrega: ' || x.nick || ' (' || x.valor || ')' from public.destaques('semana', v_de) x
               where x.categoria = 'top_total' limit 1), 'Sem entregas aprovadas na semana.');
end $$;

-- ---------- EXECUÇÃO ----------
revoke execute on function public.texto_cobranca(uuid), public.virada_semana_checklist() from public, anon, authenticated;
grant execute on function public.texto_cobranca(uuid), public.virada_semana_checklist() to authenticated;
