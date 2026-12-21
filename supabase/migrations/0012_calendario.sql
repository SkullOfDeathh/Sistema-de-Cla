-- ============================================================
-- 0012 — MÓDULO CALENDÁRIO
-- Eventos do clã + confirmação de presença (vou / nao_vou / talvez).
-- Evento não se apaga: cancela com motivo.
-- ============================================================

create table public.calendario_eventos (
  id                   uuid primary key default gen_random_uuid(),
  cla_id               uuid not null references public.clas(id),
  titulo               text not null check (length(btrim(titulo)) between 1 and 80),
  descricao            text check (length(descricao) <= 1000),
  tipo                 text not null default 'outro' check (length(tipo) <= 30),
  local                text check (length(local) <= 80),
  inicio               timestamptz not null,
  fim                  timestamptz,
  criado_por           uuid not null references public.membros(id),
  criado_em            timestamptz not null default now(),
  cancelado            boolean not null default false,
  motivo_cancelamento  text,
  check (fim is null or fim >= inicio)
);
create index calendario_ev_cla on public.calendario_eventos(cla_id, inicio);
create index calendario_ev_criador on public.calendario_eventos(criado_por);

create table public.calendario_presencas (
  evento_id      uuid not null references public.calendario_eventos(id),
  membro_id      uuid not null references public.membros(id),
  cla_id         uuid not null references public.clas(id),
  resposta       text not null check (resposta in ('vou','nao_vou','talvez')),
  atualizado_em  timestamptz not null default now(),
  primary key (evento_id, membro_id)
);
create index calendario_pres_membro on public.calendario_presencas(membro_id);
create index calendario_pres_cla    on public.calendario_presencas(cla_id);

alter table public.calendario_eventos           enable row level security;
alter table public.calendario_presencas enable row level security;

create policy calendario_ev_ler on public.calendario_eventos for select to authenticated
  using (cla_id = (select public.meu_cla()) and (select public.sou_membro()) and (select public.modulo_ligado('calendario')));
create policy calendario_pres_ler on public.calendario_presencas for select to authenticated
  using (cla_id = (select public.meu_cla()) and (select public.sou_membro()) and (select public.modulo_ligado('calendario')));

revoke all on public.calendario_eventos, public.calendario_presencas from anon;
revoke insert, update, delete, truncate on public.calendario_eventos, public.calendario_presencas from authenticated;
grant select on public.calendario_eventos, public.calendario_presencas to authenticated;

-- Resumo por evento (contagens + minha resposta) — respeita RLS
create or replace view public.calendario_resumo with (security_invoker = true) as
  select e.id, e.cla_id, e.titulo, e.descricao, e.tipo, e.local, e.inicio, e.fim, e.cancelado,
         count(*) filter (where p.resposta = 'vou')     as vou,
         count(*) filter (where p.resposta = 'talvez')  as talvez,
         count(*) filter (where p.resposta = 'nao_vou') as nao_vou,
         max(p.resposta) filter (where p.membro_id = public.meu_membro()) as minha_resposta
    from public.calendario_eventos e
    left join public.calendario_presencas p on p.evento_id = e.id
   group by e.id;
revoke all on public.calendario_resumo from anon;
grant select on public.calendario_resumo to authenticated;

-- ============================================================
-- RPCs
-- ============================================================
create or replace function public.criar_evento_cla(p_titulo text, p_inicio timestamptz, p_fim timestamptz default null,
  p_descricao text default null, p_local text default null, p_tipo text default 'outro')
returns uuid language plpgsql security definer set search_path = public as $$
declare v_cla uuid := public.exigir_modulo('calendario','calendario_gerenciar'); v_id uuid;
begin
  insert into public.calendario_eventos(cla_id, titulo, descricao, tipo, local, inicio, fim, criado_por)
  values (v_cla, btrim(p_titulo), p_descricao, coalesce(nullif(btrim(p_tipo),''),'outro'), p_local, p_inicio, p_fim, public.meu_membro())
  returning id into v_id;
  perform public.registrar_evento('calendario_eventos', v_id::text, 'criar', jsonb_build_object('titulo',p_titulo,'inicio',p_inicio));
  return v_id;
end $$;

create or replace function public.editar_evento_cla(p_evento uuid, p_titulo text default null, p_inicio timestamptz default null,
  p_fim timestamptz default null, p_descricao text default null, p_local text default null)
returns void language plpgsql security definer set search_path = public as $$
declare v_cla uuid := public.exigir_modulo('calendario','calendario_gerenciar'); v public.calendario_eventos;
begin
  select * into v from public.calendario_eventos where id = p_evento and cla_id = v_cla for update;
  if v.id is null then raise exception 'evento não encontrado'; end if;
  if v.cancelado then raise exception 'evento cancelado'; end if;
  update public.calendario_eventos set titulo = coalesce(btrim(p_titulo), titulo), inicio = coalesce(p_inicio, inicio),
         fim = coalesce(p_fim, fim), descricao = coalesce(p_descricao, descricao), local = coalesce(p_local, local)
   where id = v.id;
  perform public.registrar_evento('calendario_eventos', v.id::text, 'editar',
    jsonb_build_object('antes', jsonb_build_object('titulo',v.titulo,'inicio',v.inicio,'fim',v.fim,'descricao',v.descricao,'local',v.local)));
end $$;

create or replace function public.cancelar_evento_cla(p_evento uuid, p_motivo text)
returns void language plpgsql security definer set search_path = public as $$
declare v_cla uuid := public.exigir_modulo('calendario','calendario_gerenciar');
begin
  if coalesce(btrim(p_motivo),'') = '' then raise exception 'informe o motivo'; end if;
  update public.calendario_eventos set cancelado = true, motivo_cancelamento = p_motivo
   where id = p_evento and cla_id = v_cla and not cancelado;
  if not found then raise exception 'evento não encontrado ou já cancelado'; end if;
  perform public.registrar_evento('calendario_eventos', p_evento::text, 'cancelar', jsonb_build_object('motivo',p_motivo));
end $$;

-- Qualquer membro confirma a própria presença (troca de resposta fica no log).
create or replace function public.confirmar_presenca(p_evento uuid, p_resposta text)
returns void language plpgsql security definer set search_path = public as $$
declare v_cla uuid := public.exigir_modulo('calendario'); v public.calendario_eventos;
begin
  if p_resposta not in ('vou','nao_vou','talvez') then raise exception 'resposta inválida'; end if;
  select * into v from public.calendario_eventos where id = p_evento and cla_id = v_cla;
  if v.id is null then raise exception 'evento não encontrado'; end if;
  if v.cancelado then raise exception 'evento cancelado'; end if;
  if coalesce(v.fim, v.inicio) < now() then raise exception 'evento já passou'; end if;
  insert into public.calendario_presencas(evento_id, membro_id, cla_id, resposta)
  values (v.id, public.meu_membro(), v_cla, p_resposta)
  on conflict (evento_id, membro_id) do update set resposta = excluded.resposta, atualizado_em = now();
  perform public.registrar_evento('calendario_presencas', v.id::text, 'responder', jsonb_build_object('resposta',p_resposta));
end $$;

-- ---------- EXECUÇÃO ----------
revoke execute on all functions in schema public from public, anon;
grant execute on function
  public.criar_evento_cla(text,timestamptz,timestamptz,text,text,text),
  public.editar_evento_cla(uuid,text,timestamptz,timestamptz,text,text),
  public.cancelar_evento_cla(uuid,text),
  public.confirmar_presenca(uuid,text)
to authenticated;
do $$ begin
  if to_regprocedure('public.candidatar(text,text,text,text,text,uuid)') is not null then
    grant execute on function public.candidatar(text,text,text,text,text,uuid) to anon; end if;
  if to_regprocedure('public.vagas_abertas(text)') is not null then
    grant execute on function public.vagas_abertas(text) to anon; end if;
end $$;
