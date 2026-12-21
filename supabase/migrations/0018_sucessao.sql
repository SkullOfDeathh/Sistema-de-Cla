-- ============================================================
-- 0018 — MÓDULO SUCESSÃO
-- Segundo em comando (só o líder supremo define) + registro de decisões da liderança.
-- Histórico: troca de segundo encerra o registro anterior (ativo=false, ate=now()).
-- ============================================================

create table public.sucessao (
  id           uuid primary key default gen_random_uuid(),
  cla_id       uuid not null references public.clas(id),
  membro_id    uuid not null references public.membros(id),
  motivo       text check (length(motivo) <= 300),
  definido_por uuid not null references public.membros(id),
  desde        timestamptz not null default now(),
  ate          timestamptz,
  ativo        boolean not null default true
);
create unique index sucessao_um_ativo on public.sucessao(cla_id) where ativo;
create index sucessao_cla     on public.sucessao(cla_id, desde desc);
create index sucessao_membro  on public.sucessao(membro_id);
create index sucessao_definiu on public.sucessao(definido_por);

create table public.decisoes_lideranca (
  id               uuid primary key default gen_random_uuid(),
  cla_id           uuid not null references public.clas(id),
  titulo           text not null check (length(btrim(titulo)) between 1 and 100),
  texto            text not null check (length(btrim(texto)) between 1 and 3000),
  registrado_por   uuid not null references public.membros(id),
  criado_em        timestamptz not null default now(),
  status           text not null default 'valida' check (status in ('valida','anulada')),
  motivo_anulacao  text,
  corrige_id       uuid references public.decisoes_lideranca(id)
);
create index decisoes_cla     on public.decisoes_lideranca(cla_id, criado_em desc);
create index decisoes_por     on public.decisoes_lideranca(registrado_por);
create index decisoes_corrige on public.decisoes_lideranca(corrige_id) where corrige_id is not null;

alter table public.sucessao           enable row level security;
alter table public.decisoes_lideranca enable row level security;

-- Quem é o segundo: todo membro vê. Decisões: só liderança (sucessao_gerenciar ou relatorios_ver).
create policy sucessao_ler on public.sucessao for select to authenticated
  using (cla_id = (select public.meu_cla()) and (select public.sou_membro()) and (select public.modulo_ligado('sucessao')));
create policy decisoes_ler on public.decisoes_lideranca for select to authenticated
  using (cla_id = (select public.meu_cla()) and (select public.modulo_ligado('sucessao'))
         and ((select public.tem_permissao('sucessao_gerenciar')) or (select public.tem_permissao('relatorios_ver'))));

revoke all on public.sucessao, public.decisoes_lideranca from anon;
revoke insert, update, delete, truncate on public.sucessao, public.decisoes_lideranca from authenticated;
grant select on public.sucessao, public.decisoes_lideranca to authenticated;

-- ============================================================
-- RPCs
-- ============================================================
-- p_membro null = fica sem segundo em comando.
create or replace function public.definir_segundo_comando(p_membro uuid, p_motivo text default null)
returns uuid language plpgsql security definer set search_path = public as $$
declare v_cla uuid := public.exigir_modulo('sucessao'); v_eu uuid := public.meu_membro(); v_id uuid; v_ant uuid;
begin
  if not exists (select 1 from public.membros m left join public.patentes p on p.id = m.patente_id
                  where m.id = v_eu and (m.lider_supremo or coalesce(p.lider_supremo,false))) then
    raise exception 'só o líder supremo define o segundo em comando' using errcode = '42501';
  end if;
  if p_membro is not null then
    if not exists (select 1 from public.membros where id = p_membro and cla_id = v_cla and status = 'ativo'
                                                  and not lider_supremo and alt_de is null) then
      raise exception 'escolha um membro ativo (não alt, não o próprio líder)';
    end if;
  end if;
  update public.sucessao set ativo = false, ate = now() where cla_id = v_cla and ativo returning membro_id into v_ant;
  if p_membro is not null then
    insert into public.sucessao(cla_id, membro_id, motivo, definido_por) values (v_cla, p_membro, p_motivo, v_eu)
    returning id into v_id;
  end if;
  perform public.registrar_evento('sucessao', coalesce(v_id::text, ''), 'definir',
    jsonb_build_object('membro',p_membro,'anterior',v_ant,'motivo',p_motivo));
  return v_id;
end $$;

create or replace function public.registrar_decisao(p_titulo text, p_texto text, p_corrige uuid default null)
returns uuid language plpgsql security definer set search_path = public as $$
declare v_cla uuid := public.exigir_modulo('sucessao','sucessao_gerenciar'); v_id uuid;
begin
  if p_corrige is not null and not exists (select 1 from public.decisoes_lideranca where id = p_corrige and cla_id = v_cla and status = 'valida') then
    raise exception 'decisão a corrigir não encontrada';
  end if;
  insert into public.decisoes_lideranca(cla_id, titulo, texto, registrado_por, corrige_id)
  values (v_cla, btrim(p_titulo), btrim(p_texto), public.meu_membro(), p_corrige) returning id into v_id;
  if p_corrige is not null then
    update public.decisoes_lideranca set status = 'anulada', motivo_anulacao = 'corrigida por ' || v_id where id = p_corrige;
  end if;
  perform public.registrar_evento('decisoes_lideranca', v_id::text, 'registrar', jsonb_build_object('titulo',p_titulo,'corrige',p_corrige));
  return v_id;
end $$;

create or replace function public.anular_decisao(p_decisao uuid, p_motivo text)
returns void language plpgsql security definer set search_path = public as $$
declare v_cla uuid := public.exigir_modulo('sucessao','sucessao_gerenciar');
begin
  if coalesce(btrim(p_motivo),'') = '' then raise exception 'informe o motivo'; end if;
  update public.decisoes_lideranca set status = 'anulada', motivo_anulacao = p_motivo
   where id = p_decisao and cla_id = v_cla and status = 'valida';
  if not found then raise exception 'decisão não encontrada ou já anulada'; end if;
  perform public.registrar_evento('decisoes_lideranca', p_decisao::text, 'anular', jsonb_build_object('motivo',p_motivo));
end $$;

-- ---------- EXECUÇÃO ----------
revoke execute on all functions in schema public from public, anon;
grant execute on function
  public.definir_segundo_comando(uuid,text),
  public.registrar_decisao(text,text,uuid),
  public.anular_decisao(uuid,text)
to authenticated;
do $$ begin
  if to_regprocedure('public.candidatar(text,text,text,text,text,uuid)') is not null then
    grant execute on function public.candidatar(text,text,text,text,text,uuid) to anon; end if;
  if to_regprocedure('public.vagas_abertas(text)') is not null then
    grant execute on function public.vagas_abertas(text) to anon; end if;
end $$;
