-- ============================================================
-- 0014 — MÓDULO DEFESA
-- Escala de plantão (membro, início, fim), registro de raids feitas/sofridas, presença.
-- Nada se apaga: plantão cancela; raid anula; presença é reescrita com log.
-- ============================================================

create table public.plantoes (
  id                   uuid primary key default gen_random_uuid(),
  cla_id               uuid not null references public.clas(id),
  membro_id            uuid not null references public.membros(id),
  inicio               timestamptz not null,
  fim                  timestamptz not null,
  obs                  text check (length(obs) <= 200),
  criado_por           uuid not null references public.membros(id),
  criado_em            timestamptz not null default now(),
  cancelado            boolean not null default false,
  motivo_cancelamento  text,
  check (fim > inicio and fim - inicio <= interval '24 hours')
);
create index plantoes_cla     on public.plantoes(cla_id, inicio);
create index plantoes_membro  on public.plantoes(membro_id, inicio);
create index plantoes_criador on public.plantoes(criado_por);

create table public.raids_registro (
  id               uuid primary key default gen_random_uuid(),
  cla_id           uuid not null references public.clas(id),
  tipo             text not null check (tipo in ('feita','sofrida')),
  quando           timestamptz not null,
  contra           text not null check (length(btrim(contra)) between 1 and 80),   -- alvo ou atacante
  resultado        text not null check (resultado in ('vitoria','derrota','parcial','outro')),
  obs              text check (length(obs) <= 500),
  print_path       text,
  print_hash       text,
  print_repetido   boolean not null default false,
  registrado_por   uuid not null references public.membros(id),
  criado_em        timestamptz not null default now(),
  anulada          boolean not null default false,
  motivo_anulacao  text
);
create index raids_registro_cla  on public.raids_registro(cla_id, quando desc);
create index raids_registro_por  on public.raids_registro(registrado_por);
create index raids_registro_hash on public.raids_registro(cla_id, print_hash) where print_hash is not null;

create table public.presencas (
  id              uuid primary key default gen_random_uuid(),
  cla_id          uuid not null references public.clas(id),
  membro_id       uuid not null references public.membros(id),
  plantao_id      uuid references public.plantoes(id),
  raid_id         uuid references public.raids_registro(id),
  presente        boolean not null,
  obs             text check (length(obs) <= 200),
  registrado_por  uuid not null references public.membros(id),
  em              timestamptz not null default now(),
  check ((plantao_id is null) <> (raid_id is null))
);
create unique index presencas_plantao on public.presencas(plantao_id, membro_id) where plantao_id is not null;
create unique index presencas_raid    on public.presencas(raid_id, membro_id)    where raid_id is not null;
create index presencas_cla    on public.presencas(cla_id, em desc);
create index presencas_membro on public.presencas(membro_id);
create index presencas_por    on public.presencas(registrado_por);

alter table public.plantoes       enable row level security;
alter table public.raids_registro enable row level security;
alter table public.presencas      enable row level security;

create policy plantoes_ler on public.plantoes for select to authenticated
  using (cla_id = (select public.meu_cla()) and (select public.sou_membro()) and (select public.modulo_ligado('defesa')));
create policy raids_registro_ler on public.raids_registro for select to authenticated
  using (cla_id = (select public.meu_cla()) and (select public.sou_membro()) and (select public.modulo_ligado('defesa')));
create policy presencas_ler on public.presencas for select to authenticated
  using (cla_id = (select public.meu_cla()) and (select public.sou_membro()) and (select public.modulo_ligado('defesa')));

revoke all on public.plantoes, public.raids_registro, public.presencas from anon;
revoke insert, update, delete, truncate on public.plantoes, public.raids_registro, public.presencas from authenticated;
grant select on public.plantoes, public.raids_registro, public.presencas to authenticated;

-- ============================================================
-- RPCs
-- ============================================================
create or replace function public.criar_plantao(p_membro uuid, p_inicio timestamptz, p_fim timestamptz, p_obs text default null)
returns uuid language plpgsql security definer set search_path = public as $$
declare v_cla uuid := public.exigir_modulo('defesa','defesa_gerenciar'); v_id uuid;
begin
  if not public.membro_do_cla(p_membro, v_cla) then raise exception 'membro não é do clã'; end if;
  if exists (select 1 from public.plantoes where membro_id = p_membro and not cancelado
                and tstzrange(inicio, fim) && tstzrange(p_inicio, p_fim)) then
    raise exception 'membro já tem plantão nesse horário';
  end if;
  insert into public.plantoes(cla_id, membro_id, inicio, fim, obs, criado_por)
  values (v_cla, p_membro, p_inicio, p_fim, p_obs, public.meu_membro()) returning id into v_id;
  perform public.registrar_evento('plantoes', v_id::text, 'criar', jsonb_build_object('membro',p_membro,'inicio',p_inicio,'fim',p_fim));
  return v_id;
end $$;

create or replace function public.cancelar_plantao(p_plantao uuid, p_motivo text)
returns void language plpgsql security definer set search_path = public as $$
declare v_cla uuid := public.exigir_modulo('defesa','defesa_gerenciar');
begin
  if coalesce(btrim(p_motivo),'') = '' then raise exception 'informe o motivo'; end if;
  update public.plantoes set cancelado = true, motivo_cancelamento = p_motivo
   where id = p_plantao and cla_id = v_cla and not cancelado;
  if not found then raise exception 'plantão não encontrado ou já cancelado'; end if;
  perform public.registrar_evento('plantoes', p_plantao::text, 'cancelar', jsonb_build_object('motivo',p_motivo));
end $$;

create or replace function public.registrar_raid_defesa(p_tipo text, p_quando timestamptz, p_contra text, p_resultado text,
  p_obs text default null, p_print_path text default null, p_print_hash text default null)
returns uuid language plpgsql security definer set search_path = public as $$
declare v_cla uuid := public.exigir_modulo('defesa','defesa_gerenciar'); v_id uuid; v_rep boolean := false;
begin
  if p_print_hash is not null then
    v_rep := exists (select 1 from public.raids_registro where cla_id = v_cla and print_hash = p_print_hash);
  end if;
  insert into public.raids_registro(cla_id, tipo, quando, contra, resultado, obs, print_path, print_hash, print_repetido, registrado_por)
  values (v_cla, p_tipo, p_quando, btrim(p_contra), p_resultado, p_obs, p_print_path, p_print_hash, v_rep, public.meu_membro())
  returning id into v_id;
  perform public.registrar_evento('raids_registro', v_id::text, 'registrar',
    jsonb_build_object('tipo',p_tipo,'contra',p_contra,'resultado',p_resultado,'print_repetido',v_rep));
  return v_id;
end $$;

create or replace function public.anular_raid_defesa(p_raid uuid, p_motivo text)
returns void language plpgsql security definer set search_path = public as $$
declare v_cla uuid := public.exigir_modulo('defesa','defesa_gerenciar');
begin
  if coalesce(btrim(p_motivo),'') = '' then raise exception 'informe o motivo'; end if;
  update public.raids_registro set anulada = true, motivo_anulacao = p_motivo
   where id = p_raid and cla_id = v_cla and not anulada;
  if not found then raise exception 'raid não encontrada ou já anulada'; end if;
  perform public.registrar_evento('raids_registro', p_raid::text, 'anular', jsonb_build_object('motivo',p_motivo));
end $$;

-- Presença em plantão OU raid (exatamente um dos dois). Reenvio sobrescreve, com log do valor anterior.
create or replace function public.registrar_presenca_defesa(p_membro uuid, p_presente boolean,
  p_plantao uuid default null, p_raid uuid default null, p_obs text default null)
returns uuid language plpgsql security definer set search_path = public as $$
declare v_cla uuid := public.exigir_modulo('defesa','defesa_gerenciar'); v_id uuid; v_antes boolean;
begin
  if (p_plantao is null) = (p_raid is null) then raise exception 'informe plantão OU raid'; end if;
  if not public.membro_do_cla(p_membro, v_cla) then raise exception 'membro não é do clã'; end if;
  if p_plantao is not null then
    if not exists (select 1 from public.plantoes where id = p_plantao and cla_id = v_cla and not cancelado) then
      raise exception 'plantão não encontrado'; end if;
    select id, presente into v_id, v_antes from public.presencas where plantao_id = p_plantao and membro_id = p_membro;
  else
    if not exists (select 1 from public.raids_registro where id = p_raid and cla_id = v_cla and not anulada) then
      raise exception 'raid não encontrada'; end if;
    select id, presente into v_id, v_antes from public.presencas where raid_id = p_raid and membro_id = p_membro;
  end if;
  if v_id is null then
    insert into public.presencas(cla_id, membro_id, plantao_id, raid_id, presente, obs, registrado_por)
    values (v_cla, p_membro, p_plantao, p_raid, p_presente, p_obs, public.meu_membro()) returning id into v_id;
  else
    update public.presencas set presente = p_presente, obs = p_obs, registrado_por = public.meu_membro(), em = now()
     where id = v_id;
  end if;
  perform public.registrar_evento('presencas', v_id::text, 'registrar',
    jsonb_build_object('membro',p_membro,'presente',p_presente,'antes',v_antes,'plantao',p_plantao,'raid',p_raid));
  return v_id;
end $$;

-- ---------- EXECUÇÃO ----------
revoke execute on all functions in schema public from public, anon;
grant execute on function
  public.criar_plantao(uuid,timestamptz,timestamptz,text),
  public.cancelar_plantao(uuid,text),
  public.registrar_raid_defesa(text,timestamptz,text,text,text,text,text),
  public.anular_raid_defesa(uuid,text),
  public.registrar_presenca_defesa(uuid,boolean,uuid,uuid,text)
to authenticated;
do $$ begin
  if to_regprocedure('public.candidatar(text,text,text,text,text,uuid)') is not null then
    grant execute on function public.candidatar(text,text,text,text,text,uuid) to anon; end if;
  if to_regprocedure('public.vagas_abertas(text)') is not null then
    grant execute on function public.vagas_abertas(text) to anon; end if;
end $$;
