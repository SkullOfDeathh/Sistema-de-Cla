-- ============================================================
-- 0020 — MÓDULO RECRUTAMENTO
-- Vagas + candidaturas. Página pública (anon): vagas_abertas(slug) e candidatar(...).
-- Candidatura NÃO consulta ID nem blacklist (regra 1/2: isso só acontece na promoção).
-- Limites: 3 candidaturas por id_oxide por clã em 7 dias; 30 por clã por hora; textos curtos.
-- Aceitar candidatura não cria membro: a liderança gera um código de entrada (fluxo da 0001).
-- ============================================================

create table public.vagas (
  id          uuid primary key default gen_random_uuid(),
  cla_id      uuid not null references public.clas(id),
  titulo      text not null check (length(btrim(titulo)) between 1 and 80),
  descricao   text check (length(descricao) <= 1000),
  requisitos  text check (length(requisitos) <= 500),
  aberta      boolean not null default true,
  criada_por  uuid not null references public.membros(id),
  criada_em   timestamptz not null default now(),
  fechada_em  timestamptz
);
create index vagas_cla     on public.vagas(cla_id, aberta, criada_em desc);
create index vagas_criador on public.vagas(criada_por);

create table public.candidaturas (
  id            uuid primary key default gen_random_uuid(),
  cla_id        uuid not null references public.clas(id),
  vaga_id       uuid references public.vagas(id),
  nick          text not null check (length(btrim(nick)) between 2 and 40),
  id_oxide      text not null check (id_oxide ~ '^[0-9]{4,20}$'),
  mensagem      text check (length(mensagem) <= 500),
  contato       text check (length(contato) <= 100),
  status        text not null default 'nova' check (status in ('nova','em_analise','aceita','recusada','arquivada')),
  decidido_por  uuid,
  decidido_em   timestamptz,
  motivo        text,
  criado_em     timestamptz not null default now()
);
create index candidaturas_cla   on public.candidaturas(cla_id, status, criado_em desc);
create index candidaturas_limite on public.candidaturas(cla_id, id_oxide, criado_em desc);
create index candidaturas_vaga  on public.candidaturas(vaga_id) where vaga_id is not null;

alter table public.vagas        enable row level security;
alter table public.candidaturas enable row level security;

-- Membros veem vagas; candidaturas só quem tem recrutamento_gerenciar.
create policy vagas_ler on public.vagas for select to authenticated
  using (cla_id = (select public.meu_cla()) and (select public.sou_membro()) and (select public.modulo_ligado('recrutamento')));
create policy candidaturas_ler on public.candidaturas for select to authenticated
  using (cla_id = (select public.meu_cla()) and (select public.modulo_ligado('recrutamento'))
         and (select public.tem_permissao('recrutamento_gerenciar')));

revoke all on public.vagas, public.candidaturas from anon;
revoke insert, update, delete, truncate on public.vagas, public.candidaturas from authenticated;
grant select on public.vagas, public.candidaturas to authenticated;

-- ============================================================
-- RPCs PÚBLICAS (anon + authenticated)
-- ============================================================
create or replace function public.vagas_abertas(p_slug text)
returns table(id uuid, titulo text, descricao text, requisitos text, criada_em timestamptz)
language sql stable security definer set search_path = public as $$
  select v.id, v.titulo, v.descricao, v.requisitos, v.criada_em
    from public.vagas v
    join public.clas c on c.id = v.cla_id
   where c.slug = p_slug and v.aberta
     and coalesce((c.config->'modulos'->>'recrutamento')::boolean, false)
   order by v.criada_em desc
   limit 50
$$;

create or replace function public.candidatar(p_slug text, p_nick text, p_id_oxide text, p_mensagem text,
  p_contato text, p_vaga uuid default null)
returns boolean language plpgsql security definer set search_path = public as $$
declare v_cla uuid; v_id uuid; v_oxide text := btrim(coalesce(p_id_oxide,''));
begin
  select id into v_cla from public.clas
   where slug = p_slug and coalesce((config->'modulos'->>'recrutamento')::boolean, false);
  if v_cla is null then raise exception 'recrutamento indisponível'; end if;
  if v_oxide !~ '^[0-9]{4,20}$' then raise exception 'ID no Oxide inválido (só números)'; end if;
  if length(btrim(coalesce(p_nick,''))) not between 2 and 40 then raise exception 'nick deve ter de 2 a 40 caracteres'; end if;
  if length(coalesce(p_mensagem,'')) > 500 then raise exception 'mensagem muito longa (máx. 500)'; end if;
  if length(coalesce(p_contato,'')) > 100 then raise exception 'contato muito longo (máx. 100)'; end if;
  if p_vaga is not null and not exists (select 1 from public.vagas where id = p_vaga and cla_id = v_cla and aberta) then
    raise exception 'vaga fechada ou inexistente';
  end if;
  perform pg_advisory_xact_lock(hashtext('cand:' || v_cla::text));
  if (select count(*) from public.candidaturas
       where cla_id = v_cla and id_oxide = v_oxide and criado_em > now() - interval '7 days') >= 3 then
    raise exception 'limite de candidaturas atingido: tenta de novo em alguns dias';
  end if;
  if (select count(*) from public.candidaturas where cla_id = v_cla and criado_em > now() - interval '1 hour') >= 30 then
    raise exception 'muitas candidaturas agora: tenta mais tarde';
  end if;
  insert into public.candidaturas(cla_id, vaga_id, nick, id_oxide, mensagem, contato)
  values (v_cla, p_vaga, btrim(p_nick), v_oxide, nullif(btrim(p_mensagem),''), nullif(btrim(p_contato),''))
  returning id into v_id;
  -- registrar_evento usa meu_cla() (nulo para anon): grava o log direto
  insert into public.eventos(cla_id, tabela, registro_id, acao, ator, dados)
  values (v_cla, 'candidaturas', v_id::text, 'candidatar', auth.uid(), jsonb_build_object('vaga',p_vaga));
  return true;
end $$;

-- ============================================================
-- RPCs DA LIDERANÇA
-- ============================================================
create or replace function public.criar_vaga(p_titulo text, p_descricao text default null, p_requisitos text default null)
returns uuid language plpgsql security definer set search_path = public as $$
declare v_cla uuid := public.exigir_modulo('recrutamento','recrutamento_gerenciar'); v_id uuid;
begin
  insert into public.vagas(cla_id, titulo, descricao, requisitos, criada_por)
  values (v_cla, btrim(p_titulo), p_descricao, p_requisitos, public.meu_membro()) returning id into v_id;
  perform public.registrar_evento('vagas', v_id::text, 'criar', jsonb_build_object('titulo',p_titulo));
  return v_id;
end $$;

create or replace function public.fechar_vaga(p_vaga uuid, p_motivo text default null)
returns void language plpgsql security definer set search_path = public as $$
declare v_cla uuid := public.exigir_modulo('recrutamento','recrutamento_gerenciar');
begin
  update public.vagas set aberta = false, fechada_em = now() where id = p_vaga and cla_id = v_cla and aberta;
  if not found then raise exception 'vaga não encontrada ou já fechada'; end if;
  perform public.registrar_evento('vagas', p_vaga::text, 'fechar', jsonb_build_object('motivo',p_motivo));
end $$;

-- status: em_analise | aceita | recusada | arquivada
create or replace function public.decidir_candidatura(p_candidatura uuid, p_status text, p_motivo text default null)
returns void language plpgsql security definer set search_path = public as $$
declare v_cla uuid := public.exigir_modulo('recrutamento','recrutamento_gerenciar'); v public.candidaturas;
begin
  if p_status not in ('em_analise','aceita','recusada','arquivada') then raise exception 'status inválido'; end if;
  select * into v from public.candidaturas where id = p_candidatura and cla_id = v_cla for update;
  if v.id is null then raise exception 'candidatura não encontrada'; end if;
  if v.status in ('aceita','recusada','arquivada') then raise exception 'candidatura já decidida'; end if;
  update public.candidaturas set status = p_status, decidido_por = public.meu_membro(), decidido_em = now(), motivo = p_motivo
   where id = v.id;
  perform public.registrar_evento('candidaturas', v.id::text, p_status, jsonb_build_object('antes',v.status,'motivo',p_motivo));
end $$;

-- ---------- EXECUÇÃO ----------
revoke execute on all functions in schema public from public, anon;
grant execute on function
  public.criar_vaga(text,text,text),
  public.fechar_vaga(uuid,text),
  public.decidir_candidatura(uuid,text,text),
  public.vagas_abertas(text),
  public.candidatar(text,text,text,text,text,uuid)
to authenticated;
-- únicas funções executáveis por anon (página pública de recrutamento)
grant execute on function public.vagas_abertas(text), public.candidatar(text,text,text,text,text,uuid) to anon;
