-- ============================================================
-- 0016 — MÓDULO ALIANÇAS
-- Clãs amigos e acordos (texto, vigência, status). Nada se apaga: muda status com motivo (log).
-- ============================================================

create table public.aliancas (
  id          uuid primary key default gen_random_uuid(),
  cla_id      uuid not null references public.clas(id),
  nome_cla    text not null check (length(btrim(nome_cla)) between 1 and 60),
  tag         text check (length(tag) <= 12),
  contato     text check (length(contato) <= 120),
  obs         text check (length(obs) <= 500),
  status      text not null default 'ativa' check (status in ('ativa','suspensa','encerrada')),
  criado_por  uuid not null references public.membros(id),
  criado_em   timestamptz not null default now()
);
create index aliancas_cla     on public.aliancas(cla_id, status);
create index aliancas_criador on public.aliancas(criado_por);

create table public.aliancas_acordos (
  id               uuid primary key default gen_random_uuid(),
  cla_id           uuid not null references public.clas(id),
  alianca_id       uuid not null references public.aliancas(id),
  texto            text not null check (length(btrim(texto)) between 1 and 2000),
  vigencia_inicio  date not null default current_date,
  vigencia_fim     date,
  status           text not null default 'vigente' check (status in ('vigente','encerrado','quebrado','anulado')),
  criado_por       uuid not null references public.membros(id),
  criado_em        timestamptz not null default now(),
  check (vigencia_fim is null or vigencia_fim >= vigencia_inicio)
);
create index aliancas_acordos_alianca on public.aliancas_acordos(alianca_id);
create index aliancas_acordos_cla     on public.aliancas_acordos(cla_id, status);
create index aliancas_acordos_criador on public.aliancas_acordos(criado_por);

alter table public.aliancas         enable row level security;
alter table public.aliancas_acordos enable row level security;

create policy aliancas_ler on public.aliancas for select to authenticated
  using (cla_id = (select public.meu_cla()) and (select public.sou_membro()) and (select public.modulo_ligado('aliancas')));
create policy aliancas_acordos_ler on public.aliancas_acordos for select to authenticated
  using (cla_id = (select public.meu_cla()) and (select public.sou_membro()) and (select public.modulo_ligado('aliancas')));

revoke all on public.aliancas, public.aliancas_acordos from anon;
revoke insert, update, delete, truncate on public.aliancas, public.aliancas_acordos from authenticated;
grant select on public.aliancas, public.aliancas_acordos to authenticated;

-- ============================================================
-- RPCs
-- ============================================================
create or replace function public.registrar_alianca(p_nome_cla text, p_tag text default null,
  p_contato text default null, p_obs text default null)
returns uuid language plpgsql security definer set search_path = public as $$
declare v_cla uuid := public.exigir_modulo('aliancas','aliancas_gerenciar'); v_id uuid;
begin
  insert into public.aliancas(cla_id, nome_cla, tag, contato, obs, criado_por)
  values (v_cla, btrim(p_nome_cla), nullif(btrim(p_tag),''), p_contato, p_obs, public.meu_membro()) returning id into v_id;
  perform public.registrar_evento('aliancas', v_id::text, 'registrar', jsonb_build_object('nome_cla',p_nome_cla));
  return v_id;
end $$;

create or replace function public.mudar_status_alianca(p_alianca uuid, p_status text, p_motivo text)
returns void language plpgsql security definer set search_path = public as $$
declare v_cla uuid := public.exigir_modulo('aliancas','aliancas_gerenciar'); v public.aliancas;
begin
  if p_status not in ('ativa','suspensa','encerrada') then raise exception 'status inválido'; end if;
  if coalesce(btrim(p_motivo),'') = '' then raise exception 'informe o motivo'; end if;
  select * into v from public.aliancas where id = p_alianca and cla_id = v_cla for update;
  if v.id is null then raise exception 'aliança não encontrada'; end if;
  if v.status = 'encerrada' then raise exception 'aliança encerrada: registre uma nova'; end if;
  update public.aliancas set status = p_status where id = v.id;
  perform public.registrar_evento('aliancas', v.id::text, 'status', jsonb_build_object('antes',v.status,'depois',p_status,'motivo',p_motivo));
end $$;

create or replace function public.registrar_acordo(p_alianca uuid, p_texto text,
  p_inicio date default current_date, p_fim date default null)
returns uuid language plpgsql security definer set search_path = public as $$
declare v_cla uuid := public.exigir_modulo('aliancas','aliancas_gerenciar'); v_id uuid;
begin
  if not exists (select 1 from public.aliancas where id = p_alianca and cla_id = v_cla and status <> 'encerrada') then
    raise exception 'aliança não encontrada ou encerrada';
  end if;
  insert into public.aliancas_acordos(cla_id, alianca_id, texto, vigencia_inicio, vigencia_fim, criado_por)
  values (v_cla, p_alianca, btrim(p_texto), coalesce(p_inicio, current_date), p_fim, public.meu_membro()) returning id into v_id;
  perform public.registrar_evento('aliancas_acordos', v_id::text, 'registrar', jsonb_build_object('alianca',p_alianca));
  return v_id;
end $$;

create or replace function public.mudar_status_acordo(p_acordo uuid, p_status text, p_motivo text)
returns void language plpgsql security definer set search_path = public as $$
declare v_cla uuid := public.exigir_modulo('aliancas','aliancas_gerenciar'); v public.aliancas_acordos;
begin
  if p_status not in ('encerrado','quebrado','anulado') then raise exception 'status inválido'; end if;
  if coalesce(btrim(p_motivo),'') = '' then raise exception 'informe o motivo'; end if;
  select * into v from public.aliancas_acordos where id = p_acordo and cla_id = v_cla for update;
  if v.id is null then raise exception 'acordo não encontrado'; end if;
  if v.status <> 'vigente' then raise exception 'acordo não está vigente'; end if;
  update public.aliancas_acordos set status = p_status,
         vigencia_fim = case when p_status in ('encerrado','quebrado') then greatest(vigencia_inicio, least(coalesce(vigencia_fim, current_date), current_date)) else vigencia_fim end
   where id = v.id;
  perform public.registrar_evento('aliancas_acordos', v.id::text, 'status', jsonb_build_object('depois',p_status,'motivo',p_motivo));
end $$;

-- ---------- EXECUÇÃO ----------
revoke execute on all functions in schema public from public, anon;
grant execute on function
  public.registrar_alianca(text,text,text,text),
  public.mudar_status_alianca(uuid,text,text),
  public.registrar_acordo(uuid,text,date,date),
  public.mudar_status_acordo(uuid,text,text)
to authenticated;
do $$ begin
  if to_regprocedure('public.candidatar(text,text,text,text,text,uuid)') is not null then
    grant execute on function public.candidatar(text,text,text,text,text,uuid) to anon; end if;
  if to_regprocedure('public.vagas_abertas(text)') is not null then
    grant execute on function public.vagas_abertas(text) to anon; end if;
end $$;
