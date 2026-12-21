-- ============================================================
-- 0003 — FARM: METAS
-- Meta semanal (padrão) ou diária (clas.config.meta_periodo = 'semanal'|'diaria'), por recurso e por grupo
-- ('todos' vale para quem não tem meta do próprio grupo, ex.: 'elite', 'casual').
-- Regra 6: meta nunca muda sozinha. Só muda por definir_meta (liderança), sempre como registro NOVO
-- com vigente_desde (>= hoje); a meta que vale num dia é a mais recente com vigente_desde <= dia.
-- ============================================================

create table public.metas (
  id             uuid primary key default gen_random_uuid(),
  cla_id         uuid not null references public.clas(id),
  periodo        text not null check (periodo in ('semanal','diaria')),
  recurso_id     uuid not null references public.recursos(id),
  quantidade     int  not null check (quantidade between 0 and 100000000),
  grupo          text not null default 'todos' check (grupo ~ '^[a-z0-9_]{1,20}$'),
  vigente_desde  date not null,
  criado_por     uuid references auth.users(id),
  criado_em      timestamptz not null default clock_timestamp()  -- desempate de metas no mesmo dia
);
create index metas_busca on public.metas(cla_id, recurso_id, periodo, grupo, vigente_desde desc, criado_em desc);
create index metas_recurso on public.metas(recurso_id);
create index metas_criado_por on public.metas(criado_por);

alter table public.metas enable row level security;
create policy metas_ler on public.metas for select to authenticated
  using (cla_id = (select public.meu_cla()) and (select public.sou_membro()));
revoke all on public.metas from anon;
revoke insert, update, delete, truncate on public.metas from authenticated;
grant select on public.metas to authenticated;

-- período de meta do clã
create or replace function public.periodo_meta_cla(p_cla uuid) returns text
language sql stable security definer set search_path = public as $$
  select case when c.config->>'meta_periodo' = 'diaria' then 'diaria' else 'semanal' end
    from public.clas c where c.id = p_cla
$$;

-- interna: meta que vale (grupo próprio > 'todos'; sem meta = 0)
create or replace function public.meta_vigente(p_cla uuid, p_recurso uuid, p_grupo text, p_periodo text, p_data date)
returns int language sql stable security definer set search_path = public as $$
  select coalesce((
    select m.quantidade from public.metas m
     where m.cla_id = p_cla and m.recurso_id = p_recurso and m.periodo = p_periodo
       and m.grupo in (coalesce(p_grupo,'todos'), 'todos') and m.vigente_desde <= p_data
     order by (m.grupo = coalesce(p_grupo,'todos')) desc, m.vigente_desde desc, m.criado_em desc
     limit 1), 0)
$$;

-- RPC: liderança define meta (registro novo, nunca altera o antigo)
create or replace function public.definir_meta(p_periodo text, p_recurso_id uuid, p_quantidade int,
  p_grupo text default 'todos', p_vigente_desde date default null)
returns uuid language plpgsql security definer set search_path = public as $$
declare v_id uuid; v_desde date := coalesce(p_vigente_desde, public.hoje_br()); v_grupo text := lower(trim(coalesce(p_grupo,'todos')));
begin
  if not public.tem_permissao('farm_metas') then raise exception 'sem permissão (farm_metas)'; end if;
  if p_periodo not in ('semanal','diaria') then raise exception 'período inválido (semanal ou diaria)'; end if;
  if p_quantidade is null or p_quantidade < 0 then raise exception 'quantidade inválida'; end if;
  if v_desde < public.hoje_br() then raise exception 'meta não pode valer no passado'; end if;
  if v_grupo !~ '^[a-z0-9_]{1,20}$' then raise exception 'grupo inválido'; end if;
  if not exists (select 1 from public.recursos where id = p_recurso_id and cla_id = public.meu_cla()) then
    raise exception 'recurso não encontrado';
  end if;
  insert into public.metas(cla_id, periodo, recurso_id, quantidade, grupo, vigente_desde, criado_por)
  values (public.meu_cla(), p_periodo, p_recurso_id, p_quantidade, v_grupo, v_desde, auth.uid())
  returning id into v_id;
  perform public.registrar_evento('metas', v_id::text, 'definir',
    jsonb_build_object('periodo', p_periodo, 'recurso_id', p_recurso_id, 'quantidade', p_quantidade,
                       'grupo', v_grupo, 'vigente_desde', v_desde,
                       'antes', public.meta_vigente(public.meu_cla(), p_recurso_id, v_grupo, p_periodo, v_desde)));
  return v_id;
end $$;

-- Leitura: metas que valem hoje (uma linha por recurso/grupo/período)
create or replace function public.metas_atuais()
returns table(meta_id uuid, recurso_id uuid, recurso text, icone text, grupo text, periodo text, quantidade int, vigente_desde date)
language sql stable security definer set search_path = public as $$
  select distinct on (m.recurso_id, m.grupo, m.periodo)
         m.id, m.recurso_id, r.nome, r.icone, m.grupo, m.periodo, m.quantidade, m.vigente_desde
    from public.metas m join public.recursos r on r.id = m.recurso_id
   where m.cla_id = public.meu_cla() and public.sou_membro() and m.vigente_desde <= public.hoje_br()
   order by m.recurso_id, m.grupo, m.periodo, m.vigente_desde desc, m.criado_em desc
$$;

-- ---------- EXECUÇÃO ----------
revoke execute on function public.periodo_meta_cla(uuid), public.meta_vigente(uuid,uuid,text,text,date),
  public.definir_meta(text,uuid,int,text,date), public.metas_atuais() from public, anon, authenticated;
grant execute on function public.definir_meta(text,uuid,int,text,date), public.metas_atuais() to authenticated;
