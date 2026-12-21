-- ============================================================
-- 0011 — MÓDULO LOOT DE RAID
-- Raid (data, alvo, print) + participantes + itens + divisão por membro (versionada),
-- aprovação por loot_aprovar (quem lançou não aprova). Correção = anular + lançar de novo.
-- ============================================================

create table public.raids_loot (
  id              uuid primary key default gen_random_uuid(),
  cla_id          uuid not null references public.clas(id),
  data            date not null,
  alvo            text not null check (length(btrim(alvo)) between 1 and 80),
  print_path      text,
  print_hash      text,
  print_repetido  boolean not null default false,
  obs             text check (length(obs) <= 500),
  membro_id       uuid not null references public.membros(id),   -- quem lançou
  criado_em       timestamptz not null default now(),
  status          text not null default 'pendente'
                    check (status in ('pendente','aprovado','recusado','anulado')),
  decidido_por    uuid,
  decidido_em     timestamptz,
  motivo_decisao  text,
  corrige_id      uuid references public.raids_loot(id)
);
create index raids_loot_cla     on public.raids_loot(cla_id, data desc);
create index raids_loot_status  on public.raids_loot(cla_id, status, criado_em desc);
create index raids_loot_hash    on public.raids_loot(cla_id, print_hash) where print_hash is not null;
create index raids_loot_membro  on public.raids_loot(membro_id);
create index raids_loot_corrige on public.raids_loot(corrige_id) where corrige_id is not null;

create table public.raids_loot_participantes (
  raid_id    uuid not null references public.raids_loot(id),
  membro_id  uuid not null references public.membros(id),
  cla_id     uuid not null references public.clas(id),
  primary key (raid_id, membro_id)
);
create index raids_loot_part_membro on public.raids_loot_participantes(membro_id);
create index raids_loot_part_cla    on public.raids_loot_participantes(cla_id);

create table public.raids_loot_itens (
  id          bigint generated always as identity primary key,
  raid_id     uuid not null references public.raids_loot(id),
  cla_id      uuid not null references public.clas(id),
  item        text not null check (length(btrim(item)) between 1 and 60),
  item_chave  text generated always as (lower(btrim(item))) stored,
  qtd         integer not null check (qtd > 0 and qtd <= 100000000)
);
create index raids_loot_itens_raid on public.raids_loot_itens(raid_id);
create index raids_loot_itens_cla  on public.raids_loot_itens(cla_id);

-- Divisão versionada: nova divisão = nova versão; a vigente é a maior versão.
create table public.raids_loot_divisao (
  id          bigint generated always as identity primary key,
  raid_id     uuid not null references public.raids_loot(id),
  cla_id      uuid not null references public.clas(id),
  versao      integer not null,
  membro_id   uuid not null references public.membros(id),
  item        text not null,
  item_chave  text generated always as (lower(btrim(item))) stored,
  qtd         integer not null check (qtd > 0),
  feita_por   uuid not null,          -- membros.id
  criado_em   timestamptz not null default now()
);
create index raids_loot_div_raid   on public.raids_loot_divisao(raid_id, versao desc);
create index raids_loot_div_membro on public.raids_loot_divisao(membro_id);
create index raids_loot_div_cla    on public.raids_loot_divisao(cla_id);

alter table public.raids_loot               enable row level security;
alter table public.raids_loot_participantes enable row level security;
alter table public.raids_loot_itens         enable row level security;
alter table public.raids_loot_divisao       enable row level security;

create policy raids_loot_ler on public.raids_loot for select to authenticated
  using (cla_id = (select public.meu_cla()) and (select public.sou_membro()) and (select public.modulo_ligado('loot')));
create policy raids_loot_part_ler on public.raids_loot_participantes for select to authenticated
  using (cla_id = (select public.meu_cla()) and (select public.sou_membro()) and (select public.modulo_ligado('loot')));
create policy raids_loot_itens_ler on public.raids_loot_itens for select to authenticated
  using (cla_id = (select public.meu_cla()) and (select public.sou_membro()) and (select public.modulo_ligado('loot')));
create policy raids_loot_div_ler on public.raids_loot_divisao for select to authenticated
  using (cla_id = (select public.meu_cla()) and (select public.sou_membro()) and (select public.modulo_ligado('loot')));

revoke all on public.raids_loot, public.raids_loot_participantes, public.raids_loot_itens, public.raids_loot_divisao from anon;
revoke insert, update, delete, truncate on public.raids_loot, public.raids_loot_participantes,
  public.raids_loot_itens, public.raids_loot_divisao from authenticated;
grant select on public.raids_loot, public.raids_loot_participantes, public.raids_loot_itens,
  public.raids_loot_divisao to authenticated;

-- Divisão vigente (última versão) — respeita RLS de quem consulta
create or replace view public.loot_divisao_atual with (security_invoker = true) as
  select d.raid_id, d.cla_id, d.versao, d.membro_id, d.item, d.qtd, d.criado_em
    from public.raids_loot_divisao d
   where d.versao = (select max(d2.versao) from public.raids_loot_divisao d2 where d2.raid_id = d.raid_id);
revoke all on public.loot_divisao_atual from anon;
grant select on public.loot_divisao_atual to authenticated;

-- ============================================================
-- RPCs
-- ============================================================

-- p_itens = [{"item":"C4","qtd":3}, ...]; p_participantes = membros.id[]
create or replace function public.registrar_loot(p_data date, p_alvo text, p_participantes uuid[], p_itens jsonb,
  p_print_path text default null, p_print_hash text default null, p_obs text default null, p_corrige uuid default null)
returns uuid language plpgsql security definer set search_path = public as $$
declare v_cla uuid := public.exigir_modulo('loot','loot_registrar'); v_id uuid; v_rep boolean := false;
begin
  if p_participantes is null or cardinality(p_participantes) = 0 then raise exception 'informe os participantes'; end if;
  if exists (select 1 from unnest(p_participantes) x where not public.membro_do_cla(x, v_cla)) then
    raise exception 'participante não é membro do clã';
  end if;
  if jsonb_typeof(p_itens) <> 'array' or jsonb_array_length(p_itens) = 0 then raise exception 'informe os itens'; end if;
  if exists (select 1 from jsonb_array_elements(p_itens) e
              where coalesce(btrim(e->>'item'),'') = '' or (e->>'qtd') !~ '^[1-9][0-9]{0,8}$') then
    raise exception 'item ou quantidade inválida';
  end if;
  if p_corrige is not null and not exists (select 1 from public.raids_loot where id = p_corrige and cla_id = v_cla) then
    raise exception 'raid a corrigir não encontrada';
  end if;
  if p_print_hash is not null then
    v_rep := exists (select 1 from public.raids_loot where cla_id = v_cla and print_hash = p_print_hash);
  end if;
  insert into public.raids_loot(cla_id, data, alvo, print_path, print_hash, print_repetido, obs, membro_id, corrige_id)
  values (v_cla, p_data, btrim(p_alvo), p_print_path, p_print_hash, v_rep, p_obs, public.meu_membro(), p_corrige)
  returning id into v_id;
  insert into public.raids_loot_participantes(raid_id, membro_id, cla_id)
  select distinct v_id, x, v_cla from unnest(p_participantes) x;
  insert into public.raids_loot_itens(raid_id, cla_id, item, qtd)
  select v_id, v_cla, btrim(e->>'item'), (e->>'qtd')::int from jsonb_array_elements(p_itens) e;
  if p_corrige is not null then
    update public.raids_loot set status = 'anulado', decidido_por = public.meu_membro(), decidido_em = now(),
           motivo_decisao = 'corrigido por ' || v_id
     where id = p_corrige and status in ('pendente','aprovado');
  end if;
  perform public.registrar_evento('raids_loot', v_id::text, 'lancar',
    jsonb_build_object('alvo',p_alvo,'participantes',cardinality(p_participantes),'corrige',p_corrige,'print_repetido',v_rep));
  return v_id;
end $$;

-- p_divisao = [{"membro_id":"...","item":"C4","qtd":1}, ...]. Gera nova versão. Só com raid pendente.
create or replace function public.dividir_loot(p_raid uuid, p_divisao jsonb)
returns integer language plpgsql security definer set search_path = public as $$
declare v_cla uuid := public.exigir_modulo('loot'); v public.raids_loot; v_ver int;
begin
  if not (public.tem_permissao('loot_registrar') or public.tem_permissao('loot_aprovar')) then
    raise exception 'sem permissão' using errcode = '42501';
  end if;
  select * into v from public.raids_loot where id = p_raid and cla_id = v_cla for update;
  if v.id is null then raise exception 'raid não encontrada'; end if;
  if v.status <> 'pendente' then raise exception 'raid não está pendente'; end if;
  if jsonb_typeof(p_divisao) <> 'array' or jsonb_array_length(p_divisao) = 0 then raise exception 'informe a divisão'; end if;
  if exists (select 1 from jsonb_array_elements(p_divisao) e
              where (e->>'qtd') !~ '^[1-9][0-9]{0,8}$' or (e->>'membro_id') is null) then
    raise exception 'quantidade ou membro inválido';
  end if;
  if exists (select 1 from jsonb_array_elements(p_divisao) e
              where not exists (select 1 from public.raids_loot_participantes p
                                 where p.raid_id = v.id and p.membro_id::text = e->>'membro_id')) then
    raise exception 'divisão para quem não participou da raid';
  end if;
  if exists (
    select 1 from (select lower(btrim(e->>'item')) chave, sum((e->>'qtd')::bigint) q
                     from jsonb_array_elements(p_divisao) e group by 1) d
    left join (select item_chave, sum(qtd) q from public.raids_loot_itens where raid_id = v.id group by 1) i
           on i.item_chave = d.chave
     where i.q is null or d.q > i.q) then
    raise exception 'divisão maior que o loot ou item fora da raid';
  end if;
  select coalesce(max(versao),0) + 1 into v_ver from public.raids_loot_divisao where raid_id = v.id;
  insert into public.raids_loot_divisao(raid_id, cla_id, versao, membro_id, item, qtd, feita_por)
  select v.id, v_cla, v_ver, (e->>'membro_id')::uuid, btrim(e->>'item'), (e->>'qtd')::int, public.meu_membro()
    from jsonb_array_elements(p_divisao) e;
  perform public.registrar_evento('raids_loot', v.id::text, 'dividir', jsonb_build_object('versao',v_ver));
  return v_ver;
end $$;

create or replace function public.decidir_loot(p_raid uuid, p_aprovar boolean, p_motivo text default null)
returns void language plpgsql security definer set search_path = public as $$
declare v_cla uuid := public.exigir_modulo('loot','loot_aprovar'); v public.raids_loot;
begin
  select * into v from public.raids_loot where id = p_raid and cla_id = v_cla for update;
  if v.id is null then raise exception 'raid não encontrada'; end if;
  if v.status <> 'pendente' then raise exception 'raid não está pendente'; end if;
  if v.membro_id = public.meu_membro() then raise exception 'quem lançou não aprova o próprio loot'; end if;
  if p_aprovar and not exists (select 1 from public.raids_loot_divisao where raid_id = v.id) then
    raise exception 'registre a divisão antes de aprovar';
  end if;
  update public.raids_loot set status = case when p_aprovar then 'aprovado' else 'recusado' end,
         decidido_por = public.meu_membro(), decidido_em = now(), motivo_decisao = p_motivo
   where id = v.id;
  perform public.registrar_evento('raids_loot', v.id::text, case when p_aprovar then 'aprovar' else 'recusar' end,
    jsonb_build_object('motivo',p_motivo));
end $$;

create or replace function public.anular_loot(p_raid uuid, p_motivo text)
returns void language plpgsql security definer set search_path = public as $$
declare v_cla uuid := public.exigir_modulo('loot','loot_aprovar');
begin
  if coalesce(btrim(p_motivo),'') = '' then raise exception 'informe o motivo'; end if;
  update public.raids_loot set status = 'anulado', decidido_por = public.meu_membro(), decidido_em = now(),
         motivo_decisao = p_motivo
   where id = p_raid and cla_id = v_cla and status in ('pendente','aprovado');
  if not found then raise exception 'raid não encontrada ou já encerrada'; end if;
  perform public.registrar_evento('raids_loot', p_raid::text, 'anular', jsonb_build_object('motivo',p_motivo));
end $$;

-- ---------- EXECUÇÃO ----------
revoke execute on all functions in schema public from public, anon;
grant execute on function
  public.registrar_loot(date,text,uuid[],jsonb,text,text,text,uuid),
  public.dividir_loot(uuid,jsonb),
  public.decidir_loot(uuid,boolean,text),
  public.anular_loot(uuid,text)
to authenticated;
do $$ begin
  if to_regprocedure('public.candidatar(text,text,text,text,text,uuid)') is not null then
    grant execute on function public.candidatar(text,text,text,text,text,uuid) to anon; end if;
  if to_regprocedure('public.vagas_abertas(text)') is not null then
    grant execute on function public.vagas_abertas(text) to anon; end if;
end $$;
