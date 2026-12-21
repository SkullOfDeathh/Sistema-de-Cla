-- ============================================================
-- 0013 — MÓDULO WIPE
-- Wipes por servidor (data), confirmação de quem volta, funções do início (quem faz o quê).
-- Nada se apaga: wipe cancela com motivo; função é encerrada (ativa=false).
-- ============================================================

create table public.wipes (
  id                   uuid primary key default gen_random_uuid(),
  cla_id               uuid not null references public.clas(id),
  servidor             text not null check (length(btrim(servidor)) between 1 and 60),
  quando               timestamptz not null,
  obs                  text check (length(obs) <= 500),
  criado_por           uuid not null references public.membros(id),
  criado_em            timestamptz not null default now(),
  cancelado            boolean not null default false,
  motivo_cancelamento  text
);
create index wipes_cla     on public.wipes(cla_id, quando desc);
create index wipes_criador on public.wipes(criado_por);

create table public.wipes_confirmacoes (
  wipe_id        uuid not null references public.wipes(id),
  membro_id      uuid not null references public.membros(id),
  cla_id         uuid not null references public.clas(id),
  resposta       text not null check (resposta in ('volto','nao_volto','talvez')),
  obs            text check (length(obs) <= 200),
  atualizado_em  timestamptz not null default now(),
  primary key (wipe_id, membro_id)
);
create index wipes_conf_membro on public.wipes_confirmacoes(membro_id);
create index wipes_conf_cla    on public.wipes_confirmacoes(cla_id);

create table public.funcoes_wipe (
  id          uuid primary key default gen_random_uuid(),
  cla_id      uuid not null references public.clas(id),
  wipe_id     uuid not null references public.wipes(id),
  membro_id   uuid not null references public.membros(id),
  funcao      text not null check (length(btrim(funcao)) between 1 and 60),
  obs         text check (length(obs) <= 200),
  ativa       boolean not null default true,
  criado_por  uuid not null references public.membros(id),
  criado_em   timestamptz not null default now()
);
create index funcoes_wipe_wipe    on public.funcoes_wipe(wipe_id);
create index funcoes_wipe_membro  on public.funcoes_wipe(membro_id);
create index funcoes_wipe_criador on public.funcoes_wipe(criado_por);
create index funcoes_wipe_cla     on public.funcoes_wipe(cla_id);

alter table public.wipes              enable row level security;
alter table public.wipes_confirmacoes enable row level security;
alter table public.funcoes_wipe       enable row level security;

create policy wipes_ler on public.wipes for select to authenticated
  using (cla_id = (select public.meu_cla()) and (select public.sou_membro()) and (select public.modulo_ligado('wipe')));
create policy wipes_conf_ler on public.wipes_confirmacoes for select to authenticated
  using (cla_id = (select public.meu_cla()) and (select public.sou_membro()) and (select public.modulo_ligado('wipe')));
create policy funcoes_wipe_ler on public.funcoes_wipe for select to authenticated
  using (cla_id = (select public.meu_cla()) and (select public.sou_membro()) and (select public.modulo_ligado('wipe')));

revoke all on public.wipes, public.wipes_confirmacoes, public.funcoes_wipe from anon;
revoke insert, update, delete, truncate on public.wipes, public.wipes_confirmacoes, public.funcoes_wipe from authenticated;
grant select on public.wipes, public.wipes_confirmacoes, public.funcoes_wipe to authenticated;

-- ============================================================
-- RPCs
-- ============================================================
create or replace function public.criar_wipe(p_servidor text, p_quando timestamptz, p_obs text default null)
returns uuid language plpgsql security definer set search_path = public as $$
declare v_cla uuid := public.exigir_modulo('wipe','wipe_gerenciar'); v_id uuid;
begin
  insert into public.wipes(cla_id, servidor, quando, obs, criado_por)
  values (v_cla, btrim(p_servidor), p_quando, p_obs, public.meu_membro()) returning id into v_id;
  perform public.registrar_evento('wipes', v_id::text, 'criar', jsonb_build_object('servidor',p_servidor,'quando',p_quando));
  return v_id;
end $$;

create or replace function public.cancelar_wipe(p_wipe uuid, p_motivo text)
returns void language plpgsql security definer set search_path = public as $$
declare v_cla uuid := public.exigir_modulo('wipe','wipe_gerenciar');
begin
  if coalesce(btrim(p_motivo),'') = '' then raise exception 'informe o motivo'; end if;
  update public.wipes set cancelado = true, motivo_cancelamento = p_motivo
   where id = p_wipe and cla_id = v_cla and not cancelado;
  if not found then raise exception 'wipe não encontrado ou já cancelado'; end if;
  perform public.registrar_evento('wipes', p_wipe::text, 'cancelar', jsonb_build_object('motivo',p_motivo));
end $$;

-- Membro confirma se volta (a própria resposta).
create or replace function public.confirmar_volta_wipe(p_wipe uuid, p_resposta text, p_obs text default null)
returns void language plpgsql security definer set search_path = public as $$
declare v_cla uuid := public.exigir_modulo('wipe'); v public.wipes;
begin
  if p_resposta not in ('volto','nao_volto','talvez') then raise exception 'resposta inválida'; end if;
  select * into v from public.wipes where id = p_wipe and cla_id = v_cla;
  if v.id is null then raise exception 'wipe não encontrado'; end if;
  if v.cancelado then raise exception 'wipe cancelado'; end if;
  insert into public.wipes_confirmacoes(wipe_id, membro_id, cla_id, resposta, obs)
  values (v.id, public.meu_membro(), v_cla, p_resposta, p_obs)
  on conflict (wipe_id, membro_id) do update set resposta = excluded.resposta, obs = excluded.obs, atualizado_em = now();
  perform public.registrar_evento('wipes_confirmacoes', v.id::text, 'responder', jsonb_build_object('resposta',p_resposta));
end $$;

create or replace function public.definir_funcao_wipe(p_wipe uuid, p_membro uuid, p_funcao text, p_obs text default null)
returns uuid language plpgsql security definer set search_path = public as $$
declare v_cla uuid := public.exigir_modulo('wipe','wipe_gerenciar'); v_id uuid;
begin
  if not exists (select 1 from public.wipes where id = p_wipe and cla_id = v_cla and not cancelado) then
    raise exception 'wipe não encontrado ou cancelado';
  end if;
  if not public.membro_do_cla(p_membro, v_cla) then raise exception 'membro não é do clã'; end if;
  insert into public.funcoes_wipe(cla_id, wipe_id, membro_id, funcao, obs, criado_por)
  values (v_cla, p_wipe, p_membro, btrim(p_funcao), p_obs, public.meu_membro()) returning id into v_id;
  perform public.registrar_evento('funcoes_wipe', v_id::text, 'definir', jsonb_build_object('wipe',p_wipe,'membro',p_membro,'funcao',p_funcao));
  return v_id;
end $$;

create or replace function public.encerrar_funcao_wipe(p_funcao uuid, p_motivo text default null)
returns void language plpgsql security definer set search_path = public as $$
declare v_cla uuid := public.exigir_modulo('wipe','wipe_gerenciar');
begin
  update public.funcoes_wipe set ativa = false where id = p_funcao and cla_id = v_cla and ativa;
  if not found then raise exception 'função não encontrada ou já encerrada'; end if;
  perform public.registrar_evento('funcoes_wipe', p_funcao::text, 'encerrar', jsonb_build_object('motivo',p_motivo));
end $$;

-- ---------- EXECUÇÃO ----------
revoke execute on all functions in schema public from public, anon;
grant execute on function
  public.criar_wipe(text,timestamptz,text),
  public.cancelar_wipe(uuid,text),
  public.confirmar_volta_wipe(uuid,text,text),
  public.definir_funcao_wipe(uuid,uuid,text,text),
  public.encerrar_funcao_wipe(uuid,text)
to authenticated;
do $$ begin
  if to_regprocedure('public.candidatar(text,text,text,text,text,uuid)') is not null then
    grant execute on function public.candidatar(text,text,text,text,text,uuid) to anon; end if;
  if to_regprocedure('public.vagas_abertas(text)') is not null then
    grant execute on function public.vagas_abertas(text) to anon; end if;
end $$;
