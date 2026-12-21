-- ============================================================
-- 0017 — MÓDULO UPKEEP
-- Meta de custo da base (recurso texto, quantidade, período), separada do farm,
-- + contribuições com aprovação (tabela própria). Meta nunca muda sozinha:
-- nova meta do mesmo recurso encerra a anterior (substitui_id) por ação da liderança.
-- Períodos contados no fuso America/Sao_Paulo.
-- ============================================================

create table public.upkeep_metas (
  id             uuid primary key default gen_random_uuid(),
  cla_id         uuid not null references public.clas(id),
  recurso        text not null check (length(btrim(recurso)) between 1 and 60),
  recurso_chave  text generated always as (lower(btrim(recurso))) stored,
  quantidade     integer not null check (quantidade > 0 and quantidade <= 100000000),
  periodo        text not null check (periodo in ('dia','semana','mes')),
  vigente_desde  date not null default current_date,
  ativa          boolean not null default true,
  encerrada_em   timestamptz,
  substitui_id   uuid references public.upkeep_metas(id),
  criado_por     uuid not null references public.membros(id),
  criado_em      timestamptz not null default now()
);
create unique index upkeep_metas_uma_ativa on public.upkeep_metas(cla_id, recurso_chave) where ativa;
create index upkeep_metas_cla        on public.upkeep_metas(cla_id, ativa);
create index upkeep_metas_criador    on public.upkeep_metas(criado_por);
create index upkeep_metas_substitui  on public.upkeep_metas(substitui_id) where substitui_id is not null;

create table public.upkeep_contribuicoes (
  id              uuid primary key default gen_random_uuid(),
  cla_id          uuid not null references public.clas(id),
  meta_id         uuid not null references public.upkeep_metas(id),
  membro_id       uuid not null references public.membros(id),
  qtd             integer not null check (qtd > 0 and qtd <= 100000000),
  obs             text check (length(obs) <= 300),
  print_path      text,
  print_hash      text,
  print_repetido  boolean not null default false,
  criado_em       timestamptz not null default now(),
  status          text not null default 'pendente' check (status in ('pendente','aprovado','recusado','anulado')),
  decidido_por    uuid,
  decidido_em     timestamptz,
  motivo_decisao  text,
  corrige_id      uuid references public.upkeep_contribuicoes(id)
);
create index upkeep_contrib_cla     on public.upkeep_contribuicoes(cla_id, status, criado_em desc);
create index upkeep_contrib_meta    on public.upkeep_contribuicoes(meta_id, status, criado_em);
create index upkeep_contrib_membro  on public.upkeep_contribuicoes(membro_id);
create index upkeep_contrib_hash    on public.upkeep_contribuicoes(cla_id, print_hash) where print_hash is not null;
create index upkeep_contrib_corrige on public.upkeep_contribuicoes(corrige_id) where corrige_id is not null;

alter table public.upkeep_metas         enable row level security;
alter table public.upkeep_contribuicoes enable row level security;

create policy upkeep_metas_ler on public.upkeep_metas for select to authenticated
  using (cla_id = (select public.meu_cla()) and (select public.sou_membro()) and (select public.modulo_ligado('upkeep')));
create policy upkeep_contrib_ler on public.upkeep_contribuicoes for select to authenticated
  using (cla_id = (select public.meu_cla()) and (select public.sou_membro()) and (select public.modulo_ligado('upkeep')));

revoke all on public.upkeep_metas, public.upkeep_contribuicoes from anon;
revoke insert, update, delete, truncate on public.upkeep_metas, public.upkeep_contribuicoes from authenticated;
grant select on public.upkeep_metas, public.upkeep_contribuicoes to authenticated;

-- Início do período corrente (fuso do Brasil), uso interno
create or replace function public.upkeep_inicio_periodo(p_periodo text)
returns timestamptz language sql stable set search_path = public as $$
  select (case p_periodo
            when 'dia'    then date_trunc('day',   now() at time zone 'America/Sao_Paulo')
            when 'semana' then date_trunc('week',  now() at time zone 'America/Sao_Paulo')
            else               date_trunc('month', now() at time zone 'America/Sao_Paulo')
          end) at time zone 'America/Sao_Paulo'
$$;

-- ============================================================
-- RPCs
-- ============================================================
create or replace function public.definir_meta_upkeep(p_recurso text, p_quantidade integer, p_periodo text,
  p_vigente_desde date default current_date)
returns uuid language plpgsql security definer set search_path = public as $$
declare v_cla uuid := public.exigir_modulo('upkeep','upkeep_gerenciar'); v_ant uuid; v_id uuid;
begin
  if p_periodo not in ('dia','semana','mes') then raise exception 'período inválido'; end if;
  select id into v_ant from public.upkeep_metas
   where cla_id = v_cla and recurso_chave = lower(btrim(p_recurso)) and ativa for update;
  if v_ant is not null then
    update public.upkeep_metas set ativa = false, encerrada_em = now() where id = v_ant;
  end if;
  insert into public.upkeep_metas(cla_id, recurso, quantidade, periodo, vigente_desde, substitui_id, criado_por)
  values (v_cla, btrim(p_recurso), p_quantidade, p_periodo, coalesce(p_vigente_desde, current_date), v_ant, public.meu_membro())
  returning id into v_id;
  perform public.registrar_evento('upkeep_metas', v_id::text, 'definir',
    jsonb_build_object('recurso',p_recurso,'quantidade',p_quantidade,'periodo',p_periodo,'substitui',v_ant));
  return v_id;
end $$;

create or replace function public.encerrar_meta_upkeep(p_meta uuid, p_motivo text)
returns void language plpgsql security definer set search_path = public as $$
declare v_cla uuid := public.exigir_modulo('upkeep','upkeep_gerenciar');
begin
  if coalesce(btrim(p_motivo),'') = '' then raise exception 'informe o motivo'; end if;
  update public.upkeep_metas set ativa = false, encerrada_em = now() where id = p_meta and cla_id = v_cla and ativa;
  if not found then raise exception 'meta não encontrada ou já encerrada'; end if;
  perform public.registrar_evento('upkeep_metas', p_meta::text, 'encerrar', jsonb_build_object('motivo',p_motivo));
end $$;

-- Qualquer membro contribui (fica pendente até alguém com upkeep_gerenciar aprovar).
create or replace function public.contribuir_upkeep(p_meta uuid, p_qtd integer, p_obs text default null,
  p_print_path text default null, p_print_hash text default null)
returns uuid language plpgsql security definer set search_path = public as $$
declare v_cla uuid := public.exigir_modulo('upkeep'); v_id uuid; v_rep boolean := false;
begin
  if not exists (select 1 from public.upkeep_metas where id = p_meta and cla_id = v_cla and ativa) then
    raise exception 'meta de upkeep não encontrada ou encerrada';
  end if;
  if p_print_hash is not null then
    v_rep := exists (select 1 from public.upkeep_contribuicoes where cla_id = v_cla and print_hash = p_print_hash);
  end if;
  insert into public.upkeep_contribuicoes(cla_id, meta_id, membro_id, qtd, obs, print_path, print_hash, print_repetido)
  values (v_cla, p_meta, public.meu_membro(), p_qtd, p_obs, p_print_path, p_print_hash, v_rep) returning id into v_id;
  perform public.registrar_evento('upkeep_contribuicoes', v_id::text, 'lancar',
    jsonb_build_object('meta',p_meta,'qtd',p_qtd,'print_repetido',v_rep));
  return v_id;
end $$;

create or replace function public.decidir_upkeep(p_contribuicao uuid, p_aprovar boolean, p_motivo text default null)
returns void language plpgsql security definer set search_path = public as $$
declare v_cla uuid := public.exigir_modulo('upkeep','upkeep_gerenciar'); v public.upkeep_contribuicoes;
begin
  select * into v from public.upkeep_contribuicoes where id = p_contribuicao and cla_id = v_cla for update;
  if v.id is null then raise exception 'contribuição não encontrada'; end if;
  if v.status <> 'pendente' then raise exception 'contribuição não está pendente'; end if;
  if v.membro_id = public.meu_membro() then raise exception 'quem lançou não aprova a própria contribuição'; end if;
  update public.upkeep_contribuicoes set status = case when p_aprovar then 'aprovado' else 'recusado' end,
         decidido_por = public.meu_membro(), decidido_em = now(), motivo_decisao = p_motivo
   where id = v.id;
  perform public.registrar_evento('upkeep_contribuicoes', v.id::text, case when p_aprovar then 'aprovar' else 'recusar' end,
    jsonb_build_object('motivo',p_motivo));
end $$;

-- Anular: pendente pelo próprio autor; aprovada só por upkeep_gerenciar.
create or replace function public.anular_upkeep(p_contribuicao uuid, p_motivo text)
returns void language plpgsql security definer set search_path = public as $$
declare v_cla uuid := public.exigir_modulo('upkeep'); v public.upkeep_contribuicoes;
begin
  if coalesce(btrim(p_motivo),'') = '' then raise exception 'informe o motivo'; end if;
  select * into v from public.upkeep_contribuicoes where id = p_contribuicao and cla_id = v_cla for update;
  if v.id is null then raise exception 'contribuição não encontrada'; end if;
  if v.status not in ('pendente','aprovado') then raise exception 'contribuição já encerrada'; end if;
  if not (public.tem_permissao('upkeep_gerenciar') or (v.status = 'pendente' and v.membro_id = public.meu_membro())) then
    raise exception 'sem permissão' using errcode = '42501';
  end if;
  update public.upkeep_contribuicoes set status = 'anulado', decidido_por = public.meu_membro(), decidido_em = now(),
         motivo_decisao = p_motivo where id = v.id;
  perform public.registrar_evento('upkeep_contribuicoes', v.id::text, 'anular', jsonb_build_object('motivo',p_motivo,'antes',v.status));
end $$;

-- Situação das metas ativas no período corrente (só aprovadas contam).
create or replace function public.upkeep_situacao()
returns table(meta_id uuid, recurso text, quantidade integer, periodo text, inicio_periodo timestamptz,
              feito bigint, falta bigint, pendente bigint)
language plpgsql stable security definer set search_path = public as $$
#variable_conflict use_column
declare v_cla uuid := public.exigir_modulo('upkeep');
begin
  return query
  select m.id, m.recurso, m.quantidade, m.periodo, public.upkeep_inicio_periodo(m.periodo),
         coalesce(sum(c.qtd) filter (where c.status = 'aprovado'),0)::bigint,
         greatest(m.quantidade - coalesce(sum(c.qtd) filter (where c.status = 'aprovado'),0), 0)::bigint,
         coalesce(sum(c.qtd) filter (where c.status = 'pendente'),0)::bigint
    from public.upkeep_metas m
    left join public.upkeep_contribuicoes c
           on c.meta_id = m.id and c.criado_em >= public.upkeep_inicio_periodo(m.periodo)
   where m.cla_id = v_cla and m.ativa
   group by m.id
   order by m.recurso;
end $$;

-- ---------- EXECUÇÃO ----------
revoke execute on all functions in schema public from public, anon;
grant execute on function
  public.definir_meta_upkeep(text,integer,text,date),
  public.encerrar_meta_upkeep(uuid,text),
  public.contribuir_upkeep(uuid,integer,text,text,text),
  public.decidir_upkeep(uuid,boolean,text),
  public.anular_upkeep(uuid,text),
  public.upkeep_situacao()
to authenticated;
revoke execute on function public.upkeep_inicio_periodo(text) from authenticated;
do $$ begin
  if to_regprocedure('public.candidatar(text,text,text,text,text,uuid)') is not null then
    grant execute on function public.candidatar(text,text,text,text,text,uuid) to anon; end if;
  if to_regprocedure('public.vagas_abertas(text)') is not null then
    grant execute on function public.vagas_abertas(text) to anon; end if;
end $$;
