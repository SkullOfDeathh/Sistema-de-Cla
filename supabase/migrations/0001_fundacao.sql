-- ============================================================
-- 0001 — FUNDAÇÃO MULTI-CLÃ
-- Tenant = clã (cla_id). Todo dado de clã carrega cla_id e passa por RLS.
-- Regras: nada se apaga (sem DELETE para usuários), permissões por patente,
-- seguidor não vê nada, ficha segue o ID no Oxide.
-- ============================================================

create extension if not exists pgcrypto with schema extensions;

-- ---------- CLÃS ----------
create table public.clas (
  id          uuid primary key default gen_random_uuid(),
  slug        text not null unique check (slug ~ '^[a-z0-9-]{2,40}$'),
  nome        text not null,
  tag         text,
  tema        jsonb not null default '{}'::jsonb,   -- cores, logo, fonte
  config      jsonb not null default jsonb_build_object(
                'meta_periodo','semanal',
                'dias_risco',3,
                'dias_inativo',7,
                'modulos', jsonb_build_object(
                  'cofre',true,'loot',true,'wipe',true,'defesa',true,'battle',true,
                  'aliancas',true,'upkeep',true,'sucessao',true,'alts',true,
                  'calendario',true,'recrutamento',true,'ocr',true)),
  criado_em   timestamptz not null default now()
);

-- ---------- CATÁLOGO DE PERMISSÕES (global) ----------
create table public.permissoes (
  chave     text primary key,
  modulo    text not null,
  descricao text not null
);

insert into public.permissoes (chave, modulo, descricao) values
 ('membros_ver','membros','Ver lista e fichas do clã'),
 ('membros_gerenciar','membros','Editar fichas, status e grupo'),
 ('membros_patentes','membros','Mudar a patente de um membro'),
 ('dados_sensiveis_ver','membros','Ver idade e ID no Oxide de outros membros'),
 ('aprovacoes_membros','membros','Aprovar promoção seguidor → membro'),
 ('codigos_gerar','membros','Gerar códigos de entrada'),
 ('patentes_gerenciar','patentes','Criar/editar patentes e permissões'),
 ('farm_metas','farm','Definir metas e recursos'),
 ('farm_aprovar_entregas','farm','Aprovar ou recusar entregas'),
 ('relatorios_ver','farm','Ver números, todas as entregas e fila do líder'),
 ('cofre_ver','cofre','Ver saldo e log do cofre'),
 ('cofre_registrar','cofre','Lançar depósito/retirada/pedido de craft'),
 ('cofre_aprovar','cofre','Aprovar retiradas e movimentos do cofre'),
 ('cofre_conferir','cofre','Fazer conferência periódica do cofre'),
 ('loot_registrar','loot','Lançar loot de raid'),
 ('loot_aprovar','loot','Aprovar divisão de loot'),
 ('calendario_gerenciar','calendario','Criar eventos do clã'),
 ('wipe_gerenciar','wipe','Gerenciar calendário de wipe e funções'),
 ('defesa_gerenciar','defesa','Escala de plantão e registro de raids'),
 ('battle_gerenciar','battle','Registrar Clan Battle'),
 ('aliancas_gerenciar','aliancas','Registrar alianças e acordos'),
 ('upkeep_gerenciar','upkeep','Definir e aprovar meta de upkeep'),
 ('sucessao_gerenciar','sucessao','Definir segundo em comando e registrar decisões'),
 ('recrutamento_gerenciar','recrutamento','Gerenciar vagas e candidaturas'),
 ('blacklist_consultar','blacklist','Consultar a blacklist central'),
 ('blacklist_registrar','blacklist','Registrar ocorrência na blacklist central'),
 ('config_cla','config','Ligar/desligar módulos e mudar tema/config do clã');

-- ---------- PATENTES ----------
create table public.patentes (
  id              uuid primary key default gen_random_uuid(),
  cla_id          uuid not null references public.clas(id),
  nome            text not null,
  ordem           int  not null,           -- 1 = mais alta
  cor             text,
  lider_supremo   boolean not null default false,
  ativa           boolean not null default true,
  unique (cla_id, nome)
);
create unique index patentes_um_supremo on public.patentes(cla_id) where lider_supremo;

create table public.patente_permissoes (
  patente_id uuid not null references public.patentes(id),
  permissao  text not null references public.permissoes(chave),
  cla_id     uuid not null references public.clas(id),
  primary key (patente_id, permissao)
);

-- ---------- PERFIS (conta de login) ----------
-- papel: seguidor (sem código) | membro (tem ficha ativa ligada)
create table public.perfis (
  user_id      uuid primary key references auth.users(id),
  cla_id       uuid not null references public.clas(id),
  display_name text,
  papel        text not null default 'seguidor' check (papel in ('seguidor','membro')),
  criado_em    timestamptz not null default now()
);

-- ---------- MEMBROS / FICHAS (ligadas ao ID no Oxide) ----------
create table public.membros (
  id             uuid primary key default gen_random_uuid(),
  cla_id         uuid not null references public.clas(id),
  user_id        uuid unique references auth.users(id),
  id_oxide       text not null check (id_oxide ~ '^[0-9]{4,20}$'),
  nick           text not null,
  patente_id     uuid references public.patentes(id),
  status         text not null default 'em_teste'
                   check (status in ('em_teste','aguardando','ativo','saiu')),
  grupo          text not null default 'casual',     -- elite | casual | outro definido pelo clã
  idade          int check (idade between 8 and 99), -- opcional, só liderança vê
  alt_de         uuid references public.membros(id), -- conta secundária ligada à principal
  lider_supremo  boolean not null default false,     -- não pode ser rebaixado/removido
  entrou_em      date not null default current_date,
  saiu_em        date,
  criado_em      timestamptz not null default now(),
  unique (cla_id, id_oxide)
);
create index membros_cla on public.membros(cla_id, status);

-- histórico de nicks (nick muda, ficha segue o ID)
create table public.membros_nicks (
  id         bigint generated always as identity primary key,
  cla_id     uuid not null references public.clas(id),
  membro_id  uuid not null references public.membros(id),
  nick       text not null,
  desde      timestamptz not null default now()
);

-- ---------- CÓDIGOS DE ENTRADA (uso único, 48h) ----------
create table public.codigos_entrada (
  id          uuid primary key default gen_random_uuid(),
  cla_id      uuid not null references public.clas(id),
  codigo      text not null unique,
  criado_por  uuid not null references auth.users(id),
  criado_em   timestamptz not null default now(),
  expira_em   timestamptz not null default now() + interval '48 hours',
  usado_por   uuid references auth.users(id),
  usado_em    timestamptz,
  cancelado   boolean not null default false
);

-- ---------- PEDIDOS DE PROMOÇÃO seguidor → membro ----------
create table public.pedidos_promocao (
  id                   uuid primary key default gen_random_uuid(),
  cla_id               uuid not null references public.clas(id),
  user_id              uuid not null references auth.users(id),
  codigo_id            uuid references public.codigos_entrada(id),
  id_oxide             text not null check (id_oxide ~ '^[0-9]{4,20}$'),
  nick                 text not null,
  print_path           text,                 -- storage: prints/<cla_id>/<user_id>/...
  ocr_nick             text,
  ocr_id               text,
  ocr_confianca        numeric,
  validacao            text not null default 'pendente'
                         check (validacao in ('pendente','valido','invalido','sem_cota','erro')),
  validado_em          timestamptz,
  blacklist            jsonb,                -- resumo retornado pela central (nível, qtd)
  status               text not null default 'aberto'
                         check (status in ('aberto','aprovado','recusado')),
  decidido_por         uuid references auth.users(id),
  decidido_em          timestamptz,
  motivo               text,
  criado_em            timestamptz not null default now()
);

-- ---------- LOG DE EVENTOS (append-only, "nada se apaga") ----------
create table public.eventos (
  id          bigint generated always as identity primary key,
  cla_id      uuid not null references public.clas(id),
  tabela      text not null,
  registro_id text,
  acao        text not null,
  ator        uuid,
  dados       jsonb,
  em          timestamptz not null default now()
);
create index eventos_cla on public.eventos(cla_id, em desc);

-- índices para todas as FKs (listas sempre filtram por cla_id)
create index perfis_cla            on public.perfis(cla_id);
create index patente_perm_cla      on public.patente_permissoes(cla_id);
create index patente_perm_perm     on public.patente_permissoes(permissao);
create index membros_patente       on public.membros(patente_id);
create index if not exists membros_alt_de on public.membros(alt_de) where alt_de is not null;
create index membros_nicks_membro  on public.membros_nicks(membro_id, desde desc);
create index membros_nicks_cla     on public.membros_nicks(cla_id);
create index codigos_cla           on public.codigos_entrada(cla_id, criado_em desc);
create index codigos_criado_por    on public.codigos_entrada(criado_por);
create index codigos_usado_por     on public.codigos_entrada(usado_por) where usado_por is not null;
create index pedidos_cla           on public.pedidos_promocao(cla_id, status, criado_em desc);
create index pedidos_user          on public.pedidos_promocao(user_id, status);
create index pedidos_codigo        on public.pedidos_promocao(codigo_id);
create index pedidos_decidido_por  on public.pedidos_promocao(decidido_por) where decidido_por is not null;

-- ============================================================
-- FUNÇÕES AUXILIARES (security definer, search_path fixo)
-- ============================================================
create or replace function public.meu_cla() returns uuid
language sql stable security definer set search_path = public as $$
  select cla_id from public.perfis where user_id = auth.uid()
$$;

create or replace function public.meu_membro() returns uuid
language sql stable security definer set search_path = public as $$
  select id from public.membros
   where user_id = auth.uid() and status <> 'saiu'
$$;

create or replace function public.sou_membro() returns boolean
language sql stable security definer set search_path = public as $$
  select exists (select 1 from public.membros
                  where user_id = auth.uid() and status in ('em_teste','aguardando','ativo'))
$$;

create or replace function public.tem_permissao(p_chave text) returns boolean
language sql stable security definer set search_path = public as $$
  select exists (
    select 1 from public.membros m
    left join public.patentes p on p.id = m.patente_id and p.ativa
    where m.user_id = auth.uid()
      and m.status in ('em_teste','aguardando','ativo')
      and (m.lider_supremo or coalesce(p.lider_supremo, false)
           or exists (select 1 from public.patente_permissoes pp
                       where pp.patente_id = p.id and pp.permissao = p_chave))
  )
$$;

create or replace function public.modulo_ligado(p_modulo text) returns boolean
language sql stable security definer set search_path = public as $$
  select coalesce((c.config->'modulos'->>p_modulo)::boolean, false)
    from public.clas c where c.id = public.meu_cla()
$$;

create or replace function public.registrar_evento(p_tabela text, p_registro text, p_acao text, p_dados jsonb)
returns void language sql security definer set search_path = public as $$
  insert into public.eventos(cla_id, tabela, registro_id, acao, ator, dados)
  values (public.meu_cla(), p_tabela, p_registro, p_acao, auth.uid(), p_dados)
$$;


-- ============================================================
-- RLS
-- ============================================================
alter table public.clas               enable row level security;
alter table public.permissoes         enable row level security;
alter table public.patentes           enable row level security;
alter table public.patente_permissoes enable row level security;
alter table public.perfis             enable row level security;
alter table public.membros            enable row level security;
alter table public.membros_nicks      enable row level security;
alter table public.codigos_entrada    enable row level security;
alter table public.pedidos_promocao   enable row level security;
alter table public.eventos            enable row level security;

-- clãs: dados públicos mínimos (nome/tema) visíveis a todos para a tela de login/recrutamento
create policy clas_ler on public.clas for select using (true);
create policy clas_config on public.clas for update
  using (id = public.meu_cla() and public.tem_permissao('config_cla'))
  with check (id = public.meu_cla());

create policy permissoes_ler on public.permissoes for select to authenticated using (true);

create policy patentes_ler on public.patentes for select to authenticated
  using (cla_id = public.meu_cla() and public.sou_membro());
create policy patentes_escrever on public.patentes for insert to authenticated
  with check (cla_id = public.meu_cla() and public.tem_permissao('patentes_gerenciar') and not lider_supremo);
create policy patentes_editar on public.patentes for update to authenticated
  using (cla_id = (select public.meu_cla()) and (select public.tem_permissao('patentes_gerenciar')) and not lider_supremo)
  with check (cla_id = (select public.meu_cla()) and not lider_supremo);

create policy pp_ler on public.patente_permissoes for select to authenticated
  using (cla_id = public.meu_cla() and public.sou_membro());
-- escrita de patente_permissoes só via RPC salvar_permissoes_patente

create policy perfis_eu on public.perfis for select to authenticated
  using (user_id = (select auth.uid())
         or (cla_id = (select public.meu_cla()) and (select public.tem_permissao('aprovacoes_membros'))));
create policy perfis_nome on public.perfis for update to authenticated
  using (user_id = (select auth.uid())) with check (user_id = (select auth.uid()) and cla_id = (select public.meu_cla()));

-- membros: membro vê o clã; colunas sensíveis saem pela view membros_publico
create policy membros_ler on public.membros for select to authenticated
  using (cla_id = (select public.meu_cla())
         and (user_id = (select auth.uid()) or (select public.tem_permissao('dados_sensiveis_ver'))));
-- escrita só via RPC

create policy nicks_ler on public.membros_nicks for select to authenticated
  using (cla_id = public.meu_cla() and public.sou_membro());

create policy codigos_ler on public.codigos_entrada for select to authenticated
  using (cla_id = public.meu_cla() and public.tem_permissao('codigos_gerar'));

create policy pedidos_ler on public.pedidos_promocao for select to authenticated
  using (cla_id = (select public.meu_cla())
         and (user_id = (select auth.uid()) or (select public.tem_permissao('aprovacoes_membros'))));

create policy eventos_ler on public.eventos for select to authenticated
  using (cla_id = public.meu_cla() and public.tem_permissao('relatorios_ver'));

-- nada se apaga: sem DELETE para clientes
revoke delete, truncate on all tables in schema public from anon, authenticated;
revoke insert, update on public.membros, public.membros_nicks, public.codigos_entrada,
  public.pedidos_promocao, public.eventos, public.patente_permissoes, public.permissoes
  from anon, authenticated;
revoke all on all tables in schema public from anon;
grant select on public.clas to anon;
-- colunas editáveis por cliente (o resto só por RPC)
revoke insert, update on public.clas, public.perfis, public.patentes from authenticated;
grant update (nome, tag, tema, config) on public.clas to authenticated;
grant update (display_name) on public.perfis to authenticated;
grant insert (cla_id, nome, ordem, cor, ativa), update (nome, ordem, cor, ativa) on public.patentes to authenticated;
-- pedidos_promocao: o próprio seguidor NÃO lê o resumo da blacklist sobre si.
-- Cliente lê a tabela sem a coluna `blacklist` (selecionar colunas, não `*`);
-- a liderança lê tudo pela view `pedidos_promocao_lideranca`.
revoke select on public.pedidos_promocao from authenticated;
grant select (id, cla_id, user_id, codigo_id, id_oxide, nick, print_path, ocr_nick, ocr_id, ocr_confianca,
  validacao, validado_em, status, decidido_por, decidido_em, motivo, criado_em) on public.pedidos_promocao to authenticated;

-- view pública de membros (sem idade, sem ID de outros) — membro comum usa esta
create or replace function public.membros_publico_lista()
returns table (id uuid, cla_id uuid, nick text, patente_id uuid, patente text, patente_ordem int,
               status text, grupo text, entrou_em date, alt_de uuid, lider_supremo boolean, id_oxide text)
language sql stable security definer set search_path = public as $$
  select m.id, m.cla_id, m.nick, m.patente_id, p.nome, p.ordem,
         m.status, m.grupo, m.entrou_em, m.alt_de, m.lider_supremo,
         case when m.user_id = auth.uid() or public.tem_permissao('dados_sensiveis_ver')
              then m.id_oxide end
    from public.membros m
    left join public.patentes p on p.id = m.patente_id
   where m.cla_id = public.meu_cla() and public.sou_membro()
     and (m.user_id = auth.uid() or public.tem_permissao('membros_ver'))
$$;
create or replace view public.membros_publico with (security_invoker = true) as
  select * from public.membros_publico_lista();
revoke all on public.membros_publico from anon;
grant select on public.membros_publico to authenticated;

-- pedidos completos (com blacklist) só para quem aprova membros
create or replace function public.pedidos_promocao_lideranca_lista()
returns setof public.pedidos_promocao
language sql stable security definer set search_path = public as $$
  select * from public.pedidos_promocao
   where cla_id = public.meu_cla() and public.tem_permissao('aprovacoes_membros')
$$;
create or replace view public.pedidos_promocao_lideranca with (security_invoker = true) as
  select * from public.pedidos_promocao_lideranca_lista();
revoke all on public.pedidos_promocao_lideranca from anon;
grant select on public.pedidos_promocao_lideranca to authenticated;
-- views só de leitura
revoke insert, update, delete, truncate on public.membros_publico, public.pedidos_promocao_lideranca from authenticated;

-- ============================================================
-- RPCs DE FUNDAÇÃO
-- ============================================================

-- Primeiro acesso: cria perfil de seguidor no clã do site.
create or replace function public.entrar_no_cla(p_slug text, p_nome text)
returns uuid language plpgsql security definer set search_path = public as $$
declare v_cla uuid;
begin
  if auth.uid() is null then raise exception 'login necessário'; end if;
  select id into v_cla from public.clas where slug = p_slug;
  if v_cla is null then raise exception 'clã não encontrado'; end if;
  insert into public.perfis(user_id, cla_id, display_name)
  values (auth.uid(), v_cla, left(coalesce(p_nome,''),40))
  on conflict (user_id) do nothing;
  return (select cla_id from public.perfis where user_id = auth.uid());
end $$;

-- Gerar código de entrada (uso único, 48h)
create or replace function public.gerar_codigo_entrada()
returns text language plpgsql security definer set search_path = public as $$
declare v text;
begin
  if not public.tem_permissao('codigos_gerar') then raise exception 'sem permissão'; end if;
  v := upper(substr(encode(extensions.gen_random_bytes(6),'hex'),1,8));
  insert into public.codigos_entrada(cla_id, codigo, criado_por) values (public.meu_cla(), v, auth.uid());
  perform public.registrar_evento('codigos_entrada', v, 'gerar', null);
  return v;
end $$;

-- Seguidor usa o código + informa ID/nick (+ print) → abre pedido de promoção.
-- NÃO consulta ID nem blacklist aqui (regra 1). A validação roda quando o oficial
-- abre o pedido (edge function `promocao-validar`).
create or replace function public.pedir_promocao(p_codigo text, p_id_oxide text, p_nick text,
  p_print_path text default null, p_ocr_nick text default null, p_ocr_id text default null,
  p_ocr_confianca numeric default null)
returns uuid language plpgsql security definer set search_path = public as $$
declare v_cod public.codigos_entrada; v_id uuid;
begin
  if public.meu_cla() is null then raise exception 'sem perfil'; end if;
  if public.sou_membro() then raise exception 'você já é membro'; end if;
  select * into v_cod from public.codigos_entrada
   where codigo = upper(trim(p_codigo)) and cla_id = public.meu_cla()
   for update;
  if v_cod.id is null or v_cod.usado_por is not null or v_cod.cancelado or v_cod.expira_em < now() then
    raise exception 'código inválido, usado ou vencido';
  end if;
  if exists (select 1 from public.pedidos_promocao where user_id = auth.uid() and status = 'aberto') then
    raise exception 'já existe pedido aberto';
  end if;
  update public.codigos_entrada set usado_por = auth.uid(), usado_em = now() where id = v_cod.id;
  insert into public.pedidos_promocao(cla_id, user_id, codigo_id, id_oxide, nick, print_path,
                                      ocr_nick, ocr_id, ocr_confianca)
  values (public.meu_cla(), auth.uid(), v_cod.id, trim(p_id_oxide), left(trim(p_nick),40), p_print_path,
          p_ocr_nick, p_ocr_id, p_ocr_confianca)
  returning id into v_id;
  perform public.registrar_evento('pedidos_promocao', v_id::text, 'abrir', null);
  return v_id;
end $$;

-- Grava resultado da validação/blacklist (chamado só pela edge function com service role)
create or replace function public.gravar_validacao_promocao(p_pedido uuid, p_validacao text, p_blacklist jsonb)
returns void language sql security definer set search_path = public as $$
  update public.pedidos_promocao
     set validacao = p_validacao, validado_em = now(), blacklist = p_blacklist
   where id = p_pedido and status = 'aberto'
$$;
revoke all on function public.gravar_validacao_promocao(uuid,text,jsonb) from public, anon, authenticated;

-- Oficial decide. Aprovação exige ID válido (regra 2): nunca aprova sem validação.
create or replace function public.decidir_promocao(p_pedido uuid, p_aprovar boolean,
  p_patente uuid default null, p_motivo text default null)
returns uuid language plpgsql security definer set search_path = public as $$
declare v public.pedidos_promocao; v_membro uuid; v_pat uuid;
begin
  if not public.tem_permissao('aprovacoes_membros') then raise exception 'sem permissão'; end if;
  select * into v from public.pedidos_promocao where id = p_pedido and cla_id = public.meu_cla() for update;
  if v.id is null or v.status <> 'aberto' then raise exception 'pedido não está aberto'; end if;
  if not p_aprovar then
    update public.pedidos_promocao set status='recusado', decidido_por=auth.uid(), decidido_em=now(), motivo=p_motivo where id = v.id;
    perform public.registrar_evento('pedidos_promocao', v.id::text, 'recusar', jsonb_build_object('motivo',p_motivo));
    return null;
  end if;
  if v.validacao <> 'valido' then raise exception 'ID ainda não validado no Oxide'; end if;
  v_pat := coalesce(p_patente, (select id from public.patentes where cla_id = v.cla_id and ativa
                                  order by ordem desc limit 1));
  -- ficha segue o ID: se o ID já teve ficha (saiu e voltou), reaproveita
  select id into v_membro from public.membros where cla_id = v.cla_id and id_oxide = v.id_oxide;
  if v_membro is not null and exists (select 1 from public.membros where id = v_membro
                                        and (status <> 'saiu' or lider_supremo)) then
    raise exception 'esse ID já tem ficha ativa no clã';
  end if;
  if v_membro is null then
    insert into public.membros(cla_id, user_id, id_oxide, nick, patente_id, status)
    values (v.cla_id, v.user_id, v.id_oxide, v.nick, v_pat, 'em_teste') returning id into v_membro;
  else
    update public.membros set user_id = v.user_id, nick = v.nick, status = 'em_teste',
           patente_id = coalesce(patente_id, v_pat), saiu_em = null where id = v_membro;
  end if;
  insert into public.membros_nicks(cla_id, membro_id, nick) values (v.cla_id, v_membro, v.nick);
  update public.perfis set papel = 'membro' where user_id = v.user_id;
  update public.pedidos_promocao set status='aprovado', decidido_por=auth.uid(), decidido_em=now() where id = v.id;
  perform public.registrar_evento('pedidos_promocao', v.id::text, 'aprovar', jsonb_build_object('membro',v_membro));
  return v_membro;
end $$;

-- Editar ficha (liderança). Líder supremo é intocável por terceiros.
create or replace function public.editar_ficha(p_membro uuid, p_nick text default null,
  p_status text default null, p_grupo text default null, p_idade int default null,
  p_patente uuid default null, p_alt_de uuid default null)
returns void language plpgsql security definer set search_path = public as $$
declare v public.membros;
begin
  select * into v from public.membros where id = p_membro and cla_id = public.meu_cla() for update;
  if v.id is null then raise exception 'ficha não encontrada'; end if;
  if v.lider_supremo and v.user_id is distinct from auth.uid() then raise exception 'líder supremo não pode ser alterado'; end if;
  if v.user_id = auth.uid() and (p_status is not null or p_patente is not null) and not v.lider_supremo then
    raise exception 'não pode mudar a própria patente/status';
  end if;
  if (p_nick is not null or p_status is not null or p_grupo is not null or p_idade is not null or p_alt_de is not null)
     and not (public.tem_permissao('membros_gerenciar') or (v.user_id = auth.uid() and p_status is null and p_grupo is null and p_alt_de is null)) then
    raise exception 'sem permissão';
  end if;
  if p_patente is not null and not public.tem_permissao('membros_patentes') then raise exception 'sem permissão para patente'; end if;
  if p_patente is not null and exists (select 1 from public.patentes where id = p_patente and lider_supremo) and not v.lider_supremo then
    raise exception 'patente de líder supremo é única';
  end if;
  update public.membros set
    nick = coalesce(left(p_nick,40), nick),
    status = coalesce(p_status, status),
    saiu_em = case when p_status = 'saiu' then current_date when p_status is not null then null else saiu_em end,
    grupo = coalesce(p_grupo, grupo),
    idade = coalesce(p_idade, idade),
    patente_id = coalesce(p_patente, patente_id),
    alt_de = coalesce(p_alt_de, alt_de)
  where id = v.id;
  if p_nick is not null and p_nick <> v.nick then
    insert into public.membros_nicks(cla_id, membro_id, nick) values (v.cla_id, v.id, p_nick);
  end if;
  if p_status = 'saiu' and v.user_id is not null then
    update public.perfis set papel = 'seguidor' where user_id = v.user_id;
  end if;
  perform public.registrar_evento('membros', v.id::text, 'editar',
    jsonb_strip_nulls(jsonb_build_object('nick',p_nick,'status',p_status,'grupo',p_grupo,'patente',p_patente,'alt_de',p_alt_de,
      'antes', jsonb_build_object('nick',v.nick,'status',v.status,'grupo',v.grupo,'patente',v.patente_id))));
end $$;

-- Salvar permissões de uma patente (substitui o conjunto, com log)
create or replace function public.salvar_permissoes_patente(p_patente uuid, p_permissoes text[])
returns void language plpgsql security definer set search_path = public as $$
declare v public.patentes;
begin
  if not public.tem_permissao('patentes_gerenciar') then raise exception 'sem permissão'; end if;
  select * into v from public.patentes where id = p_patente and cla_id = public.meu_cla();
  if v.id is null then raise exception 'patente não encontrada'; end if;
  if v.lider_supremo then raise exception 'líder supremo tem todas as permissões'; end if;
  -- patente_permissoes é configuração (não histórico de membro): troca com log completo
  perform public.registrar_evento('patente_permissoes', v.id::text, 'salvar',
    jsonb_build_object('antes', (select coalesce(jsonb_agg(permissao),'[]') from public.patente_permissoes where patente_id = v.id),
                       'depois', to_jsonb(p_permissoes)));
  delete from public.patente_permissoes where patente_id = v.id;
  insert into public.patente_permissoes(patente_id, permissao, cla_id)
  select v.id, x, v.cla_id from unnest(p_permissoes) x
   where x in (select chave from public.permissoes);
end $$;

-- Minhas permissões (para o front montar menus)
create or replace function public.minhas_permissoes()
returns text[] language sql stable security definer set search_path = public as $$
  select case when not public.sou_membro() then '{}'::text[]
    else array(select chave from public.permissoes where public.tem_permissao(chave)) end
$$;

-- Bootstrap de um clã novo (só service role / dono via SQL): cria clã + 11 patentes modelo
create or replace function public.criar_cla(p_slug text, p_nome text, p_tag text, p_tema jsonb)
returns uuid language plpgsql security definer set search_path = public as $$
declare v_cla uuid; v_p uuid; r record;
begin
  insert into public.clas(slug, nome, tag, tema) values (p_slug, p_nome, p_tag, coalesce(p_tema,'{}')) returning id into v_cla;
  for r in select * from (values
    (1,'Líder',true, array[]::text[]),
    (2,'Vice-líder',false, array['membros_ver','membros_gerenciar','membros_patentes','dados_sensiveis_ver','aprovacoes_membros','codigos_gerar','patentes_gerenciar','farm_metas','farm_aprovar_entregas','relatorios_ver','cofre_ver','cofre_registrar','cofre_aprovar','cofre_conferir','loot_registrar','loot_aprovar','calendario_gerenciar','wipe_gerenciar','defesa_gerenciar','battle_gerenciar','aliancas_gerenciar','upkeep_gerenciar','sucessao_gerenciar','recrutamento_gerenciar','blacklist_consultar','blacklist_registrar']),
    (3,'Conselheiro',false, array['membros_ver','dados_sensiveis_ver','aprovacoes_membros','farm_aprovar_entregas','relatorios_ver','cofre_ver','cofre_aprovar','loot_aprovar','blacklist_consultar','blacklist_registrar']),
    (4,'Comandante',false, array['membros_ver','membros_gerenciar','farm_aprovar_entregas','relatorios_ver','cofre_ver','cofre_registrar','loot_registrar','defesa_gerenciar','battle_gerenciar','calendario_gerenciar','wipe_gerenciar']),
    (5,'Oficial',false, array['membros_ver','codigos_gerar','aprovacoes_membros','farm_aprovar_entregas','cofre_ver','cofre_registrar','loot_registrar','defesa_gerenciar']),
    (6,'Recrutador',false, array['membros_ver','codigos_gerar','recrutamento_gerenciar','blacklist_consultar']),
    (7,'Tesoureiro',false, array['membros_ver','cofre_ver','cofre_registrar','cofre_aprovar','cofre_conferir','upkeep_gerenciar']),
    (8,'Veterano',false, array['membros_ver','cofre_ver','cofre_registrar','loot_registrar']),
    (9,'Membro',false, array['membros_ver','cofre_registrar']),
    (10,'Farmer',false, array['membros_ver']),
    (11,'Recruta',false, array[]::text[])
  ) t(ordem,nome,supremo,perms) loop
    insert into public.patentes(cla_id, nome, ordem, lider_supremo) values (v_cla, r.nome, r.ordem, r.supremo) returning id into v_p;
    insert into public.patente_permissoes(patente_id, permissao, cla_id) select v_p, x, v_cla from unnest(r.perms) x;
  end loop;
  return v_cla;
end $$;
revoke all on function public.criar_cla(text,text,text,jsonb) from public, anon, authenticated;

-- Dono vira líder supremo (rodar via SQL depois do primeiro login do dono)
create or replace function public.tornar_lider_supremo(p_user uuid, p_id_oxide text, p_nick text)
returns uuid language plpgsql security definer set search_path = public as $$
declare v_cla uuid; v_m uuid;
begin
  select cla_id into v_cla from public.perfis where user_id = p_user;
  if v_cla is null then raise exception 'usuário sem perfil'; end if;
  insert into public.membros(cla_id, user_id, id_oxide, nick, patente_id, status, lider_supremo)
  values (v_cla, p_user, p_id_oxide, p_nick,
          (select id from public.patentes where cla_id = v_cla and lider_supremo), 'ativo', true)
  on conflict (cla_id, id_oxide) do update set user_id = excluded.user_id, lider_supremo = true, status='ativo'
  returning id into v_m;
  update public.perfis set papel = 'membro' where user_id = p_user;
  return v_m;
end $$;
revoke all on function public.tornar_lider_supremo(uuid,text,text) from public, anon, authenticated;

-- Funções expostas: só usuário logado; internas só service role
revoke execute on all functions in schema public from public, anon;
grant execute on all functions in schema public to authenticated;
revoke execute on function public.registrar_evento(text,text,text,jsonb) from authenticated;
revoke execute on function public.gravar_validacao_promocao(uuid,text,jsonb) from authenticated;
revoke execute on function public.criar_cla(text,text,text,jsonb) from authenticated;
revoke execute on function public.tornar_lider_supremo(uuid,text,text) from authenticated;
alter default privileges in schema public revoke execute on functions from public, anon;
