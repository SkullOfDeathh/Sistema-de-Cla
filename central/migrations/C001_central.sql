-- ============================================================
-- C001 — CENTRAL: validação de ID no Oxide + blacklist
-- Só no projeto central (nhtmkyvxtomusxiyhktg). Schema `central` NÃO exposto à API REST.
-- Acesso só pela edge function `central-api` (conexão direta SUPABASE_DB_URL, papel postgres).
-- anon/authenticated não têm nada aqui (nem USAGE no schema). RLS ligada como defesa extra.
-- Regras: blacklist só com prova; relatado → confirmado só pelo moderador; direito de resposta;
-- denúncia falsa pune o denunciante; nada se apaga (status muda, decisão fica em `moderacao`).
-- ============================================================

create extension if not exists pgcrypto with schema extensions;

create schema if not exists central;
revoke all on schema central from public, anon, authenticated;

-- ---------- CONFIG ----------
create table central.config (
  chave  text primary key,
  valor  jsonb not null
);
insert into central.config(chave, valor) values
  ('volsever_limite_dia', '45'),          -- plano Free
  ('ocorrencias_por_semana', '5'),        -- por clã autor (anti-abuso entre rivais)
  ('validacoes_por_cla_dia', '15'),       -- um clã sozinho não queima a cota de todos
  ('reconsulta_invalido_horas', '24'),
  ('punicao_dias_padrao', '30');

create or replace function central.cfg_int(p_chave text, p_padrao int)
returns int language sql stable set search_path = '' as $$
  select coalesce((select (valor #>> '{}')::int from central.config where chave = p_chave), p_padrao)
$$;

-- ---------- CLÃS DO SISTEMA ----------
create table central.clas_sistema (
  id            uuid primary key default gen_random_uuid(),
  nome          text not null,
  slug          text not null unique check (slug ~ '^[a-z0-9-]{2,40}$'),
  projeto_ref   text,                                 -- ref do projeto Supabase do clã
  segredo_hash  text not null check (segredo_hash ~ '^[0-9a-f]{64}$'),  -- sha256 hex do segredo
  ativo         boolean not null default true,
  criado_em     timestamptz not null default now()
);

-- ---------- MODERADORES (o dono) ----------
create table central.moderadores (
  id         uuid primary key default gen_random_uuid(),
  nome       text not null unique,
  descricao  text,
  ativo      boolean not null default true,
  criado_em  timestamptz not null default now()
);

-- ---------- CACHE DE VALIDAÇÃO (ID válido nunca reconsulta) ----------
create table central.id_cache (
  id_oxide       text primary key check (id_oxide ~ '^[0-9A-Z]{1,8}(-[0-9A-Z]{1,8}){0,5}$'),
  valido         boolean not null,
  consultado_em  timestamptz not null default now(),
  consultas      int not null default 1
);

-- ---------- COTA DIÁRIA DA VOLSEVER (dia UTC) ----------
create table central.cota_diaria (
  dia     date primary key,
  usadas  int not null default 0 check (usadas >= 0)
);

-- ---------- LOG DE CHAMADAS (auditoria + limite por clã) ----------
create table central.chamadas (
  id         bigint generated always as identity primary key,
  cla_id     uuid references central.clas_sistema(id),
  rota       text not null,
  id_oxide   text,
  resultado  text,
  em         timestamptz not null default now()
);
create index chamadas_cla_rota_em on central.chamadas(cla_id, rota, em desc);

-- ---------- OCORRÊNCIAS ----------
create table central.ocorrencias (
  id             uuid primary key default gen_random_uuid(),
  id_oxide       text not null check (id_oxide ~ '^[0-9A-Z]{1,8}(-[0-9A-Z]{1,8}){0,5}$'),
  nick_na_epoca  text not null check (length(nick_na_epoca) between 1 and 40),
  cla_autor      uuid not null references central.clas_sistema(id),
  autor_ref      text,           -- id do usuário no projeto do clã (auditoria; não sai na consulta)
  tipo           text not null check (tipo in ('roubo_cofre','traicao','golpe','outro')),
  descricao      text not null check (length(descricao) between 10 and 2000),
  provas         text[] not null check (cardinality(provas) between 1 and 10
                                        and array_position(provas, null) is null),
  nivel          text not null default 'relatado' check (nivel in ('relatado','confirmado')),
  status         text not null default 'ativa' check (status in ('ativa','expirada','revogada','falsa')),
  expira_em      timestamptz not null default now() + interval '180 days',
  criado_em      timestamptz not null default now()
);
create index ocorrencias_id_oxide on central.ocorrencias(id_oxide, status);
create index ocorrencias_autor_em on central.ocorrencias(cla_autor, criado_em desc);
create index ocorrencias_fila on central.ocorrencias(criado_em) where nivel = 'relatado' and status = 'ativa';
-- um clã tem no máximo 1 ocorrência ativa por ID (conta "clãs distintos" de verdade)
create unique index ocorrencias_uma_ativa_por_cla on central.ocorrencias(id_oxide, cla_autor) where status = 'ativa';

-- ---------- DIREITO DE RESPOSTA ----------
create table central.respostas (
  id             uuid primary key default gen_random_uuid(),
  ocorrencia_id  uuid not null references central.ocorrencias(id),
  cla_envio      uuid not null references central.clas_sistema(id),  -- clã que encaminhou
  texto          text not null check (length(texto) between 10 and 2000),
  contato        text check (length(contato) <= 200),                -- só moderador vê
  provas         text[] not null default '{}' check (cardinality(provas) <= 10),
  status         text not null default 'pendente' check (status in ('pendente','aceita','rejeitada')),
  criado_em      timestamptz not null default now()
);
create index respostas_ocorrencia on central.respostas(ocorrencia_id);
create index respostas_cla_envio on central.respostas(cla_envio);
create index respostas_pendentes on central.respostas(criado_em) where status = 'pendente';

-- ---------- DECISÕES DO MODERADOR (append-only) ----------
create table central.moderacao (
  id             bigint generated always as identity primary key,
  ocorrencia_id  uuid references central.ocorrencias(id),
  resposta_id    uuid references central.respostas(id),
  acao           text not null check (acao in ('confirmar','revogar','marcar_falsa','expirar',
                                               'aceitar_resposta','rejeitar_resposta')),
  motivo         text not null check (length(motivo) >= 5),
  moderador_id   uuid not null references central.moderadores(id),
  em             timestamptz not null default now(),
  check (ocorrencia_id is not null or resposta_id is not null)
);
create index moderacao_ocorrencia on central.moderacao(ocorrencia_id);
create index moderacao_resposta on central.moderacao(resposta_id);
create index moderacao_moderador on central.moderacao(moderador_id);

-- ---------- PUNIÇÃO DE DENUNCIANTE (denúncia falsa comprovada) ----------
create table central.punicoes_denunciante (
  id             bigint generated always as identity primary key,
  cla_id         uuid not null references central.clas_sistema(id),
  ocorrencia_id  uuid references central.ocorrencias(id),
  motivo         text not null,
  bloqueado_ate  timestamptz not null,
  moderador_id   uuid not null references central.moderadores(id),
  criado_em      timestamptz not null default now()
);
create index punicoes_cla_ate on central.punicoes_denunciante(cla_id, bloqueado_ate desc);
create index punicoes_ocorrencia on central.punicoes_denunciante(ocorrencia_id);
create index punicoes_moderador on central.punicoes_denunciante(moderador_id);

-- ---------- RLS (defesa em profundidade; ninguém além de postgres/service_role acessa) ----------
alter table central.config               enable row level security;
alter table central.clas_sistema         enable row level security;
alter table central.moderadores          enable row level security;
alter table central.id_cache             enable row level security;
alter table central.cota_diaria          enable row level security;
alter table central.chamadas             enable row level security;
alter table central.ocorrencias          enable row level security;
alter table central.respostas            enable row level security;
alter table central.moderacao            enable row level security;
alter table central.punicoes_denunciante enable row level security;
revoke all on all tables in schema central from public, anon, authenticated;
revoke all on all sequences in schema central from public, anon, authenticated;

-- nada se apaga: bloqueia DELETE/TRUNCATE até para quem tem privilégio (exceto via ALTER explícito)
create or replace function central.proibir_delete() returns trigger
language plpgsql set search_path = '' as $$
begin
  raise exception 'nada se apaga na central (tabela %)', tg_table_name;
end $$;
do $$
declare t text;
begin
  foreach t in array array['clas_sistema','moderadores','ocorrencias','respostas','moderacao',
                           'punicoes_denunciante','chamadas','id_cache']
  loop
    execute format('create trigger %I before delete on central.%I for each statement execute function central.proibir_delete()',
                   t || '_sem_delete', t);
    execute format('create trigger %I before truncate on central.%I for each statement execute function central.proibir_delete()',
                   t || '_sem_truncate', t);
  end loop;
end $$;
-- moderacao e punicoes são append-only (sem UPDATE)
create trigger moderacao_sem_update before update on central.moderacao
  for each statement execute function central.proibir_delete();
create trigger punicoes_sem_update before update on central.punicoes_denunciante
  for each statement execute function central.proibir_delete();

-- ============================================================
-- FUNÇÕES (chamadas pela edge function; nenhuma exposta a anon/authenticated)
-- ============================================================

-- Reserva 1 consulta da cota do dia (atômico). true = reservou; false = sem cota.
create or replace function central.reservar_cota()
returns boolean language plpgsql set search_path = '' as $$
declare v int; v_lim int := central.cfg_int('volsever_limite_dia', 45);
begin
  insert into central.cota_diaria(dia, usadas) values ((now() at time zone 'utc')::date, 1)
  on conflict (dia) do update set usadas = central.cota_diaria.usadas + 1
    where central.cota_diaria.usadas < v_lim
  returning usadas into v;
  return v is not null and v <= v_lim;
end $$;

-- Estado do cache para um ID: 'valido' | 'invalido' (recente) | 'consultar'
create or replace function central.cache_id(p_id text)
returns text language sql stable set search_path = '' as $$
  select coalesce((
    select case when c.valido then 'valido'
                when c.consultado_em > now() - make_interval(hours => central.cfg_int('reconsulta_invalido_horas', 24))
                  then 'invalido'
                else 'consultar' end
      from central.id_cache c where c.id_oxide = p_id), 'consultar')
$$;

-- Grava resultado definitivo da Volsever. Válido nunca volta a inválido.
create or replace function central.gravar_cache(p_id text, p_valido boolean)
returns void language sql set search_path = '' as $$
  insert into central.id_cache(id_oxide, valido) values (p_id, p_valido)
  on conflict (id_oxide) do update
    set valido = central.id_cache.valido or excluded.valido,
        consultado_em = case when central.id_cache.valido then central.id_cache.consultado_em else now() end,
        consultas = central.id_cache.consultas + 1
$$;

-- Clã pode validar mais um ID hoje? (limite por clã para não queimar a cota de todos)
create or replace function central.cla_pode_validar(p_cla uuid)
returns boolean language sql stable set search_path = '' as $$
  select count(*) < central.cfg_int('validacoes_por_cla_dia', 15)
    from central.chamadas
   where cla_id = p_cla and rota = 'validar-id' and resultado in ('valido','invalido','erro')
     and em >= (now() at time zone 'utc')::date
$$;

-- Status efetivo (ativa vencida conta como expirada)
create or replace function central.status_efetivo(o central.ocorrencias)
returns text language sql stable set search_path = '' as $$
  select case when o.status = 'ativa' and o.expira_em <= now() then 'expirada' else o.status end
$$;

-- Resumo para consulta (sem autor_ref, sem contato, sem caminho de prova)
create or replace function central.consultar_blacklist(p_id text)
returns jsonb language sql stable set search_path = '' as $$
  with o as (
    select x.*, central.status_efetivo(x) as st from central.ocorrencias x where x.id_oxide = p_id
  ), ativas as (select * from o where st = 'ativa')
  select jsonb_build_object(
    'id_oxide', p_id,
    'total', (select count(*) from ativas),
    'confirmadas', (select count(*) from ativas where nivel = 'confirmado'),
    'relatadas', (select count(*) from ativas where nivel = 'relatado'),
    'clas_distintos', (select count(distinct cla_autor) from ativas),
    'expiradas', (select count(*) from o where st = 'expirada'),
    'ocorrencias', coalesce((
      select jsonb_agg(jsonb_build_object(
        'id', a.id, 'tipo', a.tipo, 'nivel', a.nivel, 'nick_na_epoca', a.nick_na_epoca,
        'descricao', a.descricao, 'qtd_provas', cardinality(a.provas),
        'cla_autor', cs.nome, 'criado_em', a.criado_em, 'expira_em', a.expira_em,
        'respostas', coalesce((select jsonb_agg(jsonb_build_object(
                         'texto', r.texto, 'status', r.status, 'criado_em', r.criado_em) order by r.criado_em)
                       from central.respostas r
                      where r.ocorrencia_id = a.id and r.status <> 'rejeitada'), '[]'::jsonb))
        order by (a.nivel = 'confirmado') desc, a.criado_em desc)
      from ativas a join central.clas_sistema cs on cs.id = a.cla_autor), '[]'::jsonb),
    'consultado_em', now())
$$;

-- Registrar ocorrência (anti-abuso: clã ativo, sem punição vigente, limite semanal, provas obrigatórias)
create or replace function central.registrar_ocorrencia(p_cla uuid, p_autor_ref text, p_id text, p_nick text,
  p_tipo text, p_descricao text, p_provas text[])
returns uuid language plpgsql set search_path = '' as $$
declare v uuid; v_lim int := central.cfg_int('ocorrencias_por_semana', 5);
begin
  if not exists (select 1 from central.clas_sistema where id = p_cla and ativo) then
    raise exception 'cla_inativo';
  end if;
  if exists (select 1 from central.punicoes_denunciante where cla_id = p_cla and bloqueado_ate > now()) then
    raise exception 'cla_punido';
  end if;
  -- serializa registros do mesmo clã para o limite semanal não ser furado em paralelo
  perform pg_advisory_xact_lock(hashtextextended('central.ocorrencias:' || p_cla::text, 0));
  if (select count(*) from central.ocorrencias
       where cla_autor = p_cla and criado_em > now() - interval '7 days') >= v_lim then
    raise exception 'limite_semanal';
  end if;
  if p_provas is null or cardinality(p_provas) = 0 then raise exception 'sem_provas'; end if;
  insert into central.ocorrencias(id_oxide, nick_na_epoca, cla_autor, autor_ref, tipo, descricao, provas)
  values (p_id, left(trim(p_nick), 40), p_cla, p_autor_ref, p_tipo, trim(p_descricao), p_provas)
  returning id into v;
  return v;
exception when unique_violation then
  raise exception 'ja_registrada';
end $$;

-- Moderar ocorrência
create or replace function central.moderar_ocorrencia(p_moderador uuid, p_ocorrencia uuid, p_acao text,
  p_motivo text, p_punir_dias int default null)
returns jsonb language plpgsql set search_path = '' as $$
declare o central.ocorrencias; v_dias int;
begin
  if not exists (select 1 from central.moderadores where id = p_moderador and ativo) then
    raise exception 'moderador_invalido';
  end if;
  select * into o from central.ocorrencias where id = p_ocorrencia for update;
  if o.id is null then raise exception 'ocorrencia_nao_encontrada'; end if;
  if o.status in ('revogada','falsa') then raise exception 'ocorrencia_encerrada'; end if;
  if p_acao = 'confirmar' then
    if central.status_efetivo(o) <> 'ativa' then raise exception 'ocorrencia_nao_ativa'; end if;
    update central.ocorrencias set nivel = 'confirmado' where id = o.id;
  elsif p_acao = 'revogar' then
    update central.ocorrencias set status = 'revogada' where id = o.id;
  elsif p_acao = 'expirar' then
    update central.ocorrencias set status = 'expirada', expira_em = least(expira_em, now()) where id = o.id;
  elsif p_acao = 'marcar_falsa' then
    update central.ocorrencias set status = 'falsa' where id = o.id;
    v_dias := coalesce(p_punir_dias, central.cfg_int('punicao_dias_padrao', 30));
    if v_dias > 0 then
      insert into central.punicoes_denunciante(cla_id, ocorrencia_id, motivo, bloqueado_ate, moderador_id)
      values (o.cla_autor, o.id, p_motivo, now() + make_interval(days => v_dias), p_moderador);
    end if;
  else
    raise exception 'acao_invalida';
  end if;
  insert into central.moderacao(ocorrencia_id, acao, motivo, moderador_id)
  values (o.id, p_acao, p_motivo, p_moderador);
  return (select to_jsonb(x) - 'autor_ref' from central.ocorrencias x where x.id = o.id);
end $$;

-- Moderar resposta (direito de resposta)
create or replace function central.moderar_resposta(p_moderador uuid, p_resposta uuid, p_aceitar boolean, p_motivo text)
returns void language plpgsql set search_path = '' as $$
declare r central.respostas;
begin
  if not exists (select 1 from central.moderadores where id = p_moderador and ativo) then
    raise exception 'moderador_invalido';
  end if;
  select * into r from central.respostas where id = p_resposta for update;
  if r.id is null then raise exception 'resposta_nao_encontrada'; end if;
  if r.status <> 'pendente' then raise exception 'resposta_ja_decidida'; end if;
  update central.respostas set status = case when p_aceitar then 'aceita' else 'rejeitada' end where id = r.id;
  insert into central.moderacao(ocorrencia_id, resposta_id, acao, motivo, moderador_id)
  values (r.ocorrencia_id, r.id, case when p_aceitar then 'aceitar_resposta' else 'rejeitar_resposta' end,
          p_motivo, p_moderador);
end $$;

-- Cadastrar clã: gera segredo, grava SÓ o hash e devolve o segredo em claro UMA vez.
-- Rodar no SQL Editor do projeto central (ver docs/SETUP-CENTRAL.md).
create or replace function central.registrar_cla(p_nome text, p_slug text, p_projeto_ref text)
returns table (cla_id uuid, segredo text) language plpgsql set search_path = '' as $$
declare v_seg text := encode(extensions.gen_random_bytes(32), 'hex'); v_id uuid;
begin
  insert into central.clas_sistema(nome, slug, projeto_ref, segredo_hash)
  values (p_nome, p_slug, p_projeto_ref, encode(extensions.digest(v_seg, 'sha256'), 'hex'))
  returning id into v_id;
  return query select v_id, v_seg;
end $$;

-- Trocar segredo de um clã (vazou / rotação). Mesmo esquema: devolve o novo uma vez.
create or replace function central.trocar_segredo_cla(p_slug text)
returns table (cla_id uuid, segredo text) language plpgsql set search_path = '' as $$
declare v_seg text := encode(extensions.gen_random_bytes(32), 'hex'); v_id uuid;
begin
  update central.clas_sistema set segredo_hash = encode(extensions.digest(v_seg, 'sha256'), 'hex')
   where slug = p_slug returning id into v_id;
  if v_id is null then raise exception 'cla_nao_encontrado'; end if;
  return query select v_id, v_seg;
end $$;

revoke all on all functions in schema central from public, anon, authenticated;
alter default privileges in schema central revoke all on functions from public;
alter default privileges in schema central revoke all on tables from public, anon, authenticated;

-- ---------- STORAGE: bucket privado de provas ----------
-- Sem policies para anon/authenticated: só service role (edge function) lê/escreve,
-- com URLs assinadas de curta duração.
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('central-provas', 'central-provas', false, 20971520,
        array['image/png','image/jpeg','image/webp','video/mp4','video/webm','video/quicktime'])
on conflict (id) do update set public = false;
