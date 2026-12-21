-- ============================================================
-- 0015 — MÓDULO CLAN BATTLE
-- Batalhas + pontos e recompensas por membro. Correção = nova batalha com p_corrige (anula a antiga).
-- ============================================================

create table public.batalhas (
  id               uuid primary key default gen_random_uuid(),
  cla_id           uuid not null references public.clas(id),
  quando           timestamptz not null,
  adversario       text not null check (length(btrim(adversario)) between 1 and 80),
  resultado        text not null check (resultado in ('vitoria','derrota','empate','outro')),
  obs              text check (length(obs) <= 500),
  print_path       text,
  print_hash       text,
  print_repetido   boolean not null default false,
  registrado_por   uuid not null references public.membros(id),
  criado_em        timestamptz not null default now(),
  status           text not null default 'valida' check (status in ('valida','anulada')),
  motivo_anulacao  text,
  corrige_id       uuid references public.batalhas(id)
);
create index batalhas_cla     on public.batalhas(cla_id, quando desc);
create index batalhas_por     on public.batalhas(registrado_por);
create index batalhas_hash    on public.batalhas(cla_id, print_hash) where print_hash is not null;
create index batalhas_corrige on public.batalhas(corrige_id) where corrige_id is not null;

create table public.batalha_pontos (
  id          bigint generated always as identity primary key,
  cla_id      uuid not null references public.clas(id),
  batalha_id  uuid not null references public.batalhas(id),
  membro_id   uuid not null references public.membros(id),
  pontos      integer not null default 0 check (pontos between -1000000 and 1000000),
  recompensa  text check (length(recompensa) <= 120),
  unique (batalha_id, membro_id)
);
create index batalha_pontos_membro on public.batalha_pontos(membro_id);
create index batalha_pontos_cla    on public.batalha_pontos(cla_id);

alter table public.batalhas       enable row level security;
alter table public.batalha_pontos enable row level security;

create policy batalhas_ler on public.batalhas for select to authenticated
  using (cla_id = (select public.meu_cla()) and (select public.sou_membro()) and (select public.modulo_ligado('battle')));
create policy batalha_pontos_ler on public.batalha_pontos for select to authenticated
  using (cla_id = (select public.meu_cla()) and (select public.sou_membro()) and (select public.modulo_ligado('battle')));

revoke all on public.batalhas, public.batalha_pontos from anon;
revoke insert, update, delete, truncate on public.batalhas, public.batalha_pontos from authenticated;
grant select on public.batalhas, public.batalha_pontos to authenticated;

-- ============================================================
-- RPCs
-- ============================================================
-- p_pontos = [{"membro_id":"...","pontos":120,"recompensa":"AK"}, ...]
create or replace function public.registrar_batalha(p_quando timestamptz, p_adversario text, p_resultado text,
  p_pontos jsonb, p_obs text default null, p_print_path text default null, p_print_hash text default null,
  p_corrige uuid default null)
returns uuid language plpgsql security definer set search_path = public as $$
declare v_cla uuid := public.exigir_modulo('battle','battle_gerenciar'); v_id uuid; v_rep boolean := false;
begin
  if jsonb_typeof(coalesce(p_pontos,'[]'::jsonb)) <> 'array' then raise exception 'pontos inválidos'; end if;
  if exists (select 1 from jsonb_array_elements(coalesce(p_pontos,'[]'::jsonb)) e
              where (e->>'membro_id') is null or coalesce(e->>'pontos','0') !~ '^-?[0-9]{1,7}$'
                 or not public.membro_do_cla((e->>'membro_id')::uuid, v_cla)) then
    raise exception 'membro ou pontos inválidos';
  end if;
  if p_corrige is not null and not exists (select 1 from public.batalhas where id = p_corrige and cla_id = v_cla and status = 'valida') then
    raise exception 'batalha a corrigir não encontrada';
  end if;
  if p_print_hash is not null then
    v_rep := exists (select 1 from public.batalhas where cla_id = v_cla and print_hash = p_print_hash
                                                     and id is distinct from p_corrige);
  end if;
  insert into public.batalhas(cla_id, quando, adversario, resultado, obs, print_path, print_hash, print_repetido, registrado_por, corrige_id)
  values (v_cla, p_quando, btrim(p_adversario), p_resultado, p_obs, p_print_path, p_print_hash, v_rep, public.meu_membro(), p_corrige)
  returning id into v_id;
  insert into public.batalha_pontos(cla_id, batalha_id, membro_id, pontos, recompensa)
  select v_cla, v_id, (e->>'membro_id')::uuid, coalesce((e->>'pontos')::int,0), nullif(btrim(e->>'recompensa'),'')
    from jsonb_array_elements(coalesce(p_pontos,'[]'::jsonb)) e;
  if p_corrige is not null then
    update public.batalhas set status = 'anulada', motivo_anulacao = 'corrigida por ' || v_id where id = p_corrige;
  end if;
  perform public.registrar_evento('batalhas', v_id::text, 'registrar',
    jsonb_build_object('adversario',p_adversario,'resultado',p_resultado,'corrige',p_corrige,'print_repetido',v_rep));
  return v_id;
end $$;

create or replace function public.anular_batalha(p_batalha uuid, p_motivo text)
returns void language plpgsql security definer set search_path = public as $$
declare v_cla uuid := public.exigir_modulo('battle','battle_gerenciar');
begin
  if coalesce(btrim(p_motivo),'') = '' then raise exception 'informe o motivo'; end if;
  update public.batalhas set status = 'anulada', motivo_anulacao = p_motivo
   where id = p_batalha and cla_id = v_cla and status = 'valida';
  if not found then raise exception 'batalha não encontrada ou já anulada'; end if;
  perform public.registrar_evento('batalhas', p_batalha::text, 'anular', jsonb_build_object('motivo',p_motivo));
end $$;

-- Ranking de pontos (só batalhas válidas), opcionalmente a partir de uma data.
create or replace function public.battle_ranking(p_desde date default null)
returns table(membro_id uuid, nick text, batalhas bigint, pontos bigint)
language plpgsql stable security definer set search_path = public as $$
#variable_conflict use_column
declare v_cla uuid := public.exigir_modulo('battle');
begin
  return query
  select m.id, m.nick, count(*)::bigint, sum(bp.pontos)::bigint
    from public.batalha_pontos bp
    join public.batalhas b on b.id = bp.batalha_id and b.status = 'valida'
    join public.membros m on m.id = bp.membro_id
   where bp.cla_id = v_cla and (p_desde is null or b.quando >= p_desde)
   group by m.id, m.nick
   order by 4 desc, 2;
end $$;

-- ---------- EXECUÇÃO ----------
revoke execute on all functions in schema public from public, anon;
grant execute on function
  public.registrar_batalha(timestamptz,text,text,jsonb,text,text,text,uuid),
  public.anular_batalha(uuid,text),
  public.battle_ranking(date)
to authenticated;
do $$ begin
  if to_regprocedure('public.candidatar(text,text,text,text,text,uuid)') is not null then
    grant execute on function public.candidatar(text,text,text,text,text,uuid) to anon; end if;
  if to_regprocedure('public.vagas_abertas(text)') is not null then
    grant execute on function public.vagas_abertas(text) to anon; end if;
end $$;
