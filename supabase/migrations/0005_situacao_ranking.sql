-- ============================================================
-- 0005 — FARM: AUSÊNCIA, STATUS (ativo/risco/inativo), RANKING, MINHA SITUAÇÃO
-- Só entregas APROVADAS contam. Status automático por clã (clas.config.dias_risco / dias_inativo):
-- dias sem entrega aprovada (desde a última aprovada ou a entrada) sem contar dias de ausência avisada.
-- Ausência ativa hoje → status 'ausente' (pausa a cobrança).
-- ============================================================

create table public.ausencias (
  id             uuid primary key default gen_random_uuid(),
  cla_id         uuid not null references public.clas(id),
  membro_id      uuid not null references public.membros(id),
  de             date not null,
  ate            date not null,
  motivo         text check (length(motivo) <= 200),
  status         text not null default 'ativa' check (status in ('ativa','cancelada')),
  criado_por     uuid references auth.users(id),
  criado_em      timestamptz not null default now(),
  cancelada_por  uuid references auth.users(id),
  cancelada_em   timestamptz,
  motivo_cancelamento text,
  check (ate >= de)
);
create index ausencias_cla on public.ausencias(cla_id, status, ate);
create index ausencias_membro on public.ausencias(membro_id, de);
create index ausencias_criado_por on public.ausencias(criado_por);
create index ausencias_cancelada_por on public.ausencias(cancelada_por) where cancelada_por is not null;

alter table public.ausencias enable row level security;
create policy ausencias_ler on public.ausencias for select to authenticated
  using (cla_id = (select public.meu_cla())
         and (membro_id = (select public.meu_membro())
              or (select public.tem_permissao('relatorios_ver'))
              or (select public.tem_permissao('membros_gerenciar'))
              or (select public.tem_permissao('farm_aprovar_entregas'))));
revoke all on public.ausencias from anon;
revoke insert, update, delete, truncate on public.ausencias from authenticated;
grant select on public.ausencias to authenticated;

-- ---------- internas ----------
-- quem pode ver números de todos (liderança do farm)
create or replace function public.lideranca_farm() returns boolean
language sql stable security definer set search_path = public as $$
  select public.tem_permissao('relatorios_ver') or public.tem_permissao('membros_gerenciar')
      or public.tem_permissao('farm_aprovar_entregas')
$$;

-- soma aprovada por membro e recurso num intervalo de dias
create or replace function public.somas_aprovadas(p_cla uuid, p_de date, p_ate date)
returns table(membro_id uuid, recurso_id uuid, qtd bigint)
language sql stable security definer set search_path = public as $$
  select e.membro_id, (i->>'recurso_id')::uuid, sum((i->>'qtd')::bigint)
    from public.entregas e cross join lateral jsonb_array_elements(e.itens) i
   where e.cla_id = p_cla and e.status = 'aprovado' and e.data between p_de and p_ate
   group by 1, 2
$$;

-- status calculado de todas as fichas ativas do clã
create or replace function public.calcular_status(p_cla uuid)
returns table(membro_id uuid, ultima_entrega date, dias_sem_entrega int, ausente_ate date, status text)
language sql stable security definer set search_path = public as $$
  with cfg as (
    select coalesce((config->>'dias_risco')::int, 3) risco, coalesce((config->>'dias_inativo')::int, 7) inativo,
           public.hoje_br() hoje
      from public.clas where id = p_cla),
  base as (
    select m.id, m.entrou_em,
           (select max(e.data) from public.entregas e where e.membro_id = m.id and e.status = 'aprovado') ult
      from public.membros m
     where m.cla_id = p_cla and m.status <> 'saiu'),
  calc as (
    select b.id, b.ult,
           (select count(*)::int from generate_series(greatest(coalesce(b.ult, b.entrou_em), b.entrou_em) + 1, cfg.hoje, interval '1 day') d
             where not exists (select 1 from public.ausencias a where a.membro_id = b.id and a.status = 'ativa'
                                 and d::date between a.de and a.ate)) dias,
           (select max(a.ate) from public.ausencias a where a.membro_id = b.id and a.status = 'ativa'
               and cfg.hoje between a.de and a.ate) aus
      from base b, cfg)
  select c.id, c.ult, c.dias, c.aus,
         case when c.aus is not null then 'ausente'
              when c.dias >= cfg.inativo then 'inativo'
              when c.dias >= cfg.risco then 'risco'
              else 'ativo' end
    from calc c, cfg
$$;

-- ---------- RPC: avisar ausência (a própria) ----------
create or replace function public.avisar_ausencia(p_de date, p_ate date, p_motivo text default null)
returns uuid language plpgsql security definer set search_path = public as $$
declare v_eu uuid := public.meu_membro(); v_id uuid; v_hoje date := public.hoje_br();
begin
  if v_eu is null or not public.sou_membro() then raise exception 'sem acesso: só membros do clã'; end if;
  if p_de is null or p_ate is null or p_ate < p_de then raise exception 'data inválida (fim antes do início)'; end if;
  if p_de < v_hoje - 2 then raise exception 'ausência não pode começar no passado (máx. 2 dias atrás)'; end if;
  if p_de > v_hoje + 60 then raise exception 'ausência muito no futuro (máx. 60 dias)'; end if;
  if p_ate - p_de > 30 then raise exception 'ausência de no máximo 30 dias'; end if;
  if exists (select 1 from public.ausencias where membro_id = v_eu and status = 'ativa'
              and daterange(de, ate, '[]') && daterange(p_de, p_ate, '[]')) then
    raise exception 'já tem ausência nesse período';
  end if;
  insert into public.ausencias(cla_id, membro_id, de, ate, motivo, criado_por)
  values (public.meu_cla(), v_eu, p_de, p_ate, left(p_motivo, 200), auth.uid())
  returning id into v_id;
  perform public.registrar_evento('ausencias', v_id::text, 'avisar', jsonb_build_object('de', p_de, 'ate', p_ate, 'motivo', p_motivo));
  return v_id;
end $$;

-- ---------- RPC: cancelar ausência (autor ou membros_gerenciar) ----------
create or replace function public.cancelar_ausencia(p_ausencia uuid, p_motivo text default null)
returns void language plpgsql security definer set search_path = public as $$
declare v public.ausencias;
begin
  if not public.sou_membro() then raise exception 'sem acesso: só membros do clã'; end if;
  select * into v from public.ausencias where id = p_ausencia and cla_id = public.meu_cla() for update;
  if v.id is null then raise exception 'ausência não encontrada'; end if;
  if v.membro_id <> public.meu_membro() and not public.tem_permissao('membros_gerenciar') then
    raise exception 'sem permissão para cancelar esta ausência';
  end if;
  if v.status <> 'ativa' then raise exception 'ausência já cancelada'; end if;
  update public.ausencias set status = 'cancelada', cancelada_por = auth.uid(), cancelada_em = now(),
         motivo_cancelamento = p_motivo where id = v.id;
  perform public.registrar_evento('ausencias', v.id::text, 'cancelar', jsonb_build_object('motivo', p_motivo));
end $$;

-- ---------- RPC: status de todos (liderança) ----------
create or replace function public.status_membros()
returns table(membro_id uuid, nick text, grupo text, patente text, patente_ordem int, ultima_entrega date,
              dias_sem_entrega int, ausente_ate date, status text)
language plpgsql stable security definer set search_path = public as $$
begin
  if not public.lideranca_farm() then raise exception 'sem permissão (relatorios_ver)'; end if;
  return query
  select m.id, m.nick, m.grupo, p.nome, p.ordem, s.ultima_entrega, s.dias_sem_entrega, s.ausente_ate, s.status
    from public.calcular_status(public.meu_cla()) s
    join public.membros m on m.id = s.membro_id
    left join public.patentes p on p.id = m.patente_id
   order by case s.status when 'inativo' then 1 when 'risco' then 2 when 'ausente' then 3 else 4 end,
            s.dias_sem_entrega desc, m.nick;
end $$;

-- ---------- RPC: ranking (dia | semana), só aprovadas ----------
create or replace function public.ranking(p_periodo text, p_ref date default null)
returns table(posicao int, membro_id uuid, nick text, grupo text, total bigint, itens jsonb)
language plpgsql stable security definer set search_path = public as $$
declare v_ref date := coalesce(p_ref, public.hoje_br()); v_de date; v_ate date;
begin
  if not public.sou_membro() then raise exception 'sem acesso: só membros do clã'; end if;
  if p_periodo = 'dia' then v_de := v_ref; v_ate := v_ref;
  elsif p_periodo = 'semana' then v_de := public.inicio_semana(v_ref); v_ate := v_de + 6;
  else raise exception 'período inválido (dia ou semana)'; end if;
  return query
  select rank() over (order by sum(s.qtd) desc)::int, m.id, m.nick, m.grupo, sum(s.qtd)::bigint,
         jsonb_agg(jsonb_build_object('recurso_id', r.id, 'recurso', r.nome, 'icone', r.icone, 'qtd', s.qtd) order by r.ordem)
    from public.somas_aprovadas(public.meu_cla(), v_de, v_ate) s
    join public.membros m on m.id = s.membro_id
    join public.recursos r on r.id = s.recurso_id
   group by m.id, m.nick, m.grupo
   order by 1, m.nick;
end $$;

-- ---------- interna: situação de uma ficha no período de meta atual ----------
-- jsonb: {membro_id, nick, periodo, inicio, fim, grupo, status, dias_sem_entrega, ausente_ate, meta_batida,
--         itens:[{recurso_id, recurso, icone, meta, feito, pendente, falta}]}
create or replace function public.situacao_de(p_membro uuid)
returns jsonb language plpgsql stable security definer set search_path = public as $$
declare v_m public.membros; v_per text; v_de date; v_ate date; v_st record; v_itens jsonb;
begin
  select * into v_m from public.membros where id = p_membro;
  if v_m.id is null then return null; end if;
  v_per := public.periodo_meta_cla(v_m.cla_id);
  if v_per = 'diaria' then v_de := public.hoje_br(); v_ate := v_de;
  else v_de := public.inicio_semana(public.hoje_br()); v_ate := v_de + 6; end if;
  select * into v_st from public.calcular_status(v_m.cla_id) s where s.membro_id = v_m.id;
  select coalesce(jsonb_agg(jsonb_build_object('recurso_id', x.id, 'recurso', x.nome, 'icone', x.icone,
            'meta', x.meta, 'feito', x.feito, 'pendente', x.pend, 'falta', greatest(x.meta - x.feito, 0)) order by x.ordem), '[]')
    into v_itens
    from (select r.id, r.nome, r.icone, r.ordem,
                 public.meta_vigente(v_m.cla_id, r.id, v_m.grupo, v_per, v_ate) meta,
                 coalesce((select s.qtd from public.somas_aprovadas(v_m.cla_id, v_de, v_ate) s
                            where s.membro_id = v_m.id and s.recurso_id = r.id), 0) feito,
                 coalesce((select sum((i->>'qtd')::bigint) from public.entregas e, jsonb_array_elements(e.itens) i
                            where e.membro_id = v_m.id and e.status = 'pendente' and e.data between v_de and v_ate
                              and (i->>'recurso_id')::uuid = r.id), 0) pend
            from public.recursos r where r.cla_id = v_m.cla_id and r.ativo) x;
  return jsonb_build_object('membro_id', v_m.id, 'nick', v_m.nick, 'periodo', v_per, 'inicio', v_de, 'fim', v_ate,
    'grupo', v_m.grupo, 'status', v_st.status, 'dias_sem_entrega', v_st.dias_sem_entrega, 'ausente_ate', v_st.ausente_ate,
    'meta_batida', not exists (select 1 from jsonb_array_elements(v_itens) i where (i->>'falta')::bigint > 0)
                   and exists (select 1 from jsonb_array_elements(v_itens) i where (i->>'meta')::bigint > 0),
    'itens', v_itens);
end $$;

-- ---------- RPC: minha situação (meta, feito, pendente, falta, status) ----------
create or replace function public.minha_situacao()
returns jsonb language plpgsql stable security definer set search_path = public as $$
begin
  if public.meu_membro() is null or not public.sou_membro() then raise exception 'sem acesso: só membros do clã'; end if;
  return public.situacao_de(public.meu_membro());
end $$;

-- ---------- EXECUÇÃO ----------
revoke execute on function public.lideranca_farm(), public.somas_aprovadas(uuid,date,date), public.calcular_status(uuid), public.situacao_de(uuid),
  public.avisar_ausencia(date,date,text), public.cancelar_ausencia(uuid,text), public.status_membros(),
  public.ranking(text,date), public.minha_situacao() from public, anon, authenticated;
grant execute on function public.avisar_ausencia(date,date,text), public.cancelar_ausencia(uuid,text),
  public.status_membros(), public.ranking(text,date), public.minha_situacao() to authenticated;
