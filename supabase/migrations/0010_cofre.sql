-- ============================================================
-- 0010 — MÓDULO COFRE
-- Movimentos (depósito/retirada) com aprovação de terceiro, saldo calculado
-- só com aprovados, conferências periódicas com divergência, pedidos de craft.
-- Também cria os helpers internos usados por todos os módulos 0010–0029.
-- Nada se apaga: correção = anular + lançar de novo (corrige_id).
-- ============================================================

-- ---------- HELPERS INTERNOS DOS MÓDULOS ----------
-- Garante: logado, membro do clã, módulo ligado e (opcional) permissão. Devolve o cla_id.
create or replace function public.exigir_modulo(p_modulo text, p_permissao text default null)
returns uuid language plpgsql stable security definer set search_path = public as $$
declare v_cla uuid := public.meu_cla();
begin
  if auth.uid() is null or v_cla is null or not public.sou_membro() then
    raise exception 'sem acesso: só membros do clã' using errcode = '42501';
  end if;
  if not public.modulo_ligado(p_modulo) then
    raise exception 'módulo % desligado neste clã', p_modulo using errcode = '42501';
  end if;
  if p_permissao is not null and not public.tem_permissao(p_permissao) then
    raise exception 'sem permissão (%)', p_permissao using errcode = '42501';
  end if;
  return v_cla;
end $$;

-- Membro (ficha não-saída) pertence ao clã informado?
create or replace function public.membro_do_cla(p_membro uuid, p_cla uuid)
returns boolean language sql stable security definer set search_path = public as $$
  select exists (select 1 from public.membros
                  where id = p_membro and cla_id = p_cla and status <> 'saiu')
$$;

-- ---------- MOVIMENTOS ----------
create table public.cofre_movimentos (
  id              uuid primary key default gen_random_uuid(),
  cla_id          uuid not null references public.clas(id),
  tipo            text not null check (tipo in ('deposito','retirada')),
  item            text not null check (length(btrim(item)) between 1 and 60),
  item_chave      text generated always as (lower(btrim(item))) stored,
  qtd             integer not null check (qtd > 0 and qtd <= 100000000),
  motivo          text check (length(motivo) <= 300),
  print_path      text,
  print_hash      text,
  print_repetido  boolean not null default false,
  membro_id       uuid not null references public.membros(id),   -- quem lançou
  criado_em       timestamptz not null default now(),
  status          text not null default 'pendente'
                    check (status in ('pendente','aprovado','recusado','anulado')),
  decidido_por    uuid,                                           -- membros.id
  decidido_em     timestamptz,
  motivo_decisao  text,
  corrige_id      uuid references public.cofre_movimentos(id)
);
create index cofre_mov_cla      on public.cofre_movimentos(cla_id, criado_em desc);
create index cofre_mov_status   on public.cofre_movimentos(cla_id, status, criado_em desc);
create index cofre_mov_saldo    on public.cofre_movimentos(cla_id, item_chave) where status = 'aprovado';
create index cofre_mov_hash     on public.cofre_movimentos(cla_id, print_hash) where print_hash is not null;
create index cofre_mov_membro   on public.cofre_movimentos(membro_id);
create index cofre_mov_corrige  on public.cofre_movimentos(corrige_id) where corrige_id is not null;

-- ---------- CONFERÊNCIAS ----------
create table public.cofre_conferencias (
  id                 uuid primary key default gen_random_uuid(),
  cla_id             uuid not null references public.clas(id),
  membro_id          uuid not null references public.membros(id),
  print_path         text,
  print_hash         text,
  print_repetido     boolean not null default false,
  obs                text check (length(obs) <= 500),
  total_divergencias integer not null default 0,
  status             text not null default 'registrada' check (status in ('registrada','anulada')),
  motivo_anulacao    text,
  criado_em          timestamptz not null default now()
);
create index cofre_conf_cla    on public.cofre_conferencias(cla_id, criado_em desc);
create index cofre_conf_membro on public.cofre_conferencias(membro_id);

create table public.cofre_conferencia_itens (
  id              bigint generated always as identity primary key,
  cla_id          uuid not null references public.clas(id),
  conferencia_id  uuid not null references public.cofre_conferencias(id),
  item            text not null,
  item_chave      text not null,
  contado         bigint,            -- null = item com saldo no sistema que não foi contado
  saldo_sistema   bigint not null,
  divergencia     bigint             -- contado - saldo_sistema (null se não contado)
);
create index cofre_conf_itens on public.cofre_conferencia_itens(conferencia_id);
create index cofre_conf_itens_cla on public.cofre_conferencia_itens(cla_id);

-- ---------- PEDIDOS DE CRAFT ----------
create table public.pedidos_craft (
  id              uuid primary key default gen_random_uuid(),
  cla_id          uuid not null references public.clas(id),
  membro_id       uuid not null references public.membros(id),    -- quem pediu
  item            text not null check (length(btrim(item)) between 1 and 60),
  qtd             integer not null check (qtd > 0 and qtd <= 1000000),
  motivo          text check (length(motivo) <= 300),
  status          text not null default 'aberto'
                    check (status in ('aberto','aceito','pronto','entregue','recusado','cancelado')),
  responsavel_id  uuid references public.membros(id),
  obs             text check (length(obs) <= 300),
  criado_em       timestamptz not null default now(),
  atualizado_em   timestamptz not null default now()
);
create index pedidos_craft_cla on public.pedidos_craft(cla_id, status, criado_em desc);
create index pedidos_craft_membro on public.pedidos_craft(membro_id);
create index pedidos_craft_resp on public.pedidos_craft(responsavel_id) where responsavel_id is not null;

-- ---------- RLS ----------
alter table public.cofre_movimentos        enable row level security;
alter table public.cofre_conferencias      enable row level security;
alter table public.cofre_conferencia_itens enable row level security;
alter table public.pedidos_craft           enable row level security;

create policy cofre_mov_ler on public.cofre_movimentos for select to authenticated
  using (cla_id = (select public.meu_cla()) and (select public.modulo_ligado('cofre'))
         and ((select public.tem_permissao('cofre_ver')) or membro_id = (select public.meu_membro())));
create policy cofre_conf_ler on public.cofre_conferencias for select to authenticated
  using (cla_id = (select public.meu_cla()) and (select public.modulo_ligado('cofre'))
         and (select public.tem_permissao('cofre_ver')));
create policy cofre_conf_itens_ler on public.cofre_conferencia_itens for select to authenticated
  using (cla_id = (select public.meu_cla()) and (select public.modulo_ligado('cofre'))
         and (select public.tem_permissao('cofre_ver')));
create policy pedidos_craft_ler on public.pedidos_craft for select to authenticated
  using (cla_id = (select public.meu_cla()) and (select public.modulo_ligado('cofre'))
         and ((select public.tem_permissao('cofre_ver')) or membro_id = (select public.meu_membro())));

revoke all on public.cofre_movimentos, public.cofre_conferencias, public.cofre_conferencia_itens,
  public.pedidos_craft from anon;
revoke insert, update, delete, truncate on public.cofre_movimentos, public.cofre_conferencias,
  public.cofre_conferencia_itens, public.pedidos_craft from authenticated;
grant select on public.cofre_movimentos, public.cofre_conferencias, public.cofre_conferencia_itens,
  public.pedidos_craft to authenticated;

-- ============================================================
-- RPCs
-- ============================================================

-- Saldo por item: só movimentos aprovados.
create or replace function public.cofre_saldo()
returns table(item text, saldo bigint, ultima_movimentacao timestamptz)
language plpgsql stable security definer set search_path = public as $$
#variable_conflict use_column
declare v_cla uuid := public.exigir_modulo('cofre','cofre_ver');
begin
  return query
  select (array_agg(m.item order by m.criado_em desc))[1],
         sum(case when m.tipo = 'deposito' then m.qtd else -m.qtd end)::bigint,
         max(m.criado_em)
    from public.cofre_movimentos m
   where m.cla_id = v_cla and m.status = 'aprovado'
   group by m.item_chave
   order by 1;
end $$;

-- Lança depósito ou retirada (sempre pendente; outra pessoa com cofre_aprovar decide).
create or replace function public.registrar_movimento_cofre(p_tipo text, p_item text, p_qtd integer,
  p_motivo text default null, p_print_path text default null, p_print_hash text default null)
returns uuid language plpgsql security definer set search_path = public as $$
declare v_cla uuid := public.exigir_modulo('cofre','cofre_registrar'); v_id uuid; v_rep boolean := false;
begin
  if p_tipo not in ('deposito','retirada') then raise exception 'tipo inválido'; end if;
  if p_tipo = 'retirada' and coalesce(btrim(p_motivo),'') = '' then raise exception 'retirada exige motivo'; end if;
  if p_print_hash is not null then
    v_rep := exists (select 1 from public.cofre_movimentos where cla_id = v_cla and print_hash = p_print_hash);
  end if;
  insert into public.cofre_movimentos(cla_id, tipo, item, qtd, motivo, print_path, print_hash, print_repetido, membro_id)
  values (v_cla, p_tipo, btrim(p_item), p_qtd, nullif(btrim(p_motivo),''), p_print_path, p_print_hash, v_rep, public.meu_membro())
  returning id into v_id;
  perform public.registrar_evento('cofre_movimentos', v_id::text, 'lancar',
    jsonb_build_object('tipo',p_tipo,'item',p_item,'qtd',p_qtd,'print_repetido',v_rep));
  return v_id;
end $$;

-- Aprovar/recusar. Quem lançou não decide o próprio. Retirada não pode deixar saldo negativo.
create or replace function public.decidir_movimento_cofre(p_mov uuid, p_aprovar boolean, p_motivo text default null)
returns void language plpgsql security definer set search_path = public as $$
declare v_cla uuid := public.exigir_modulo('cofre','cofre_aprovar'); v public.cofre_movimentos; v_saldo bigint;
begin
  select * into v from public.cofre_movimentos where id = p_mov and cla_id = v_cla for update;
  if v.id is null then raise exception 'movimento não encontrado'; end if;
  if v.status <> 'pendente' then raise exception 'movimento não está pendente'; end if;
  if v.membro_id = public.meu_membro() then raise exception 'quem lançou não aprova o próprio movimento'; end if;
  if p_aprovar and v.tipo = 'retirada' then
    perform pg_advisory_xact_lock(hashtext('cofre:' || v_cla::text || ':' || v.item_chave));
    select coalesce(sum(case when tipo = 'deposito' then qtd else -qtd end),0) into v_saldo
      from public.cofre_movimentos where cla_id = v_cla and item_chave = v.item_chave and status = 'aprovado';
    if v_saldo < v.qtd then raise exception 'saldo insuficiente de % (tem %, pediu %)', v.item, v_saldo, v.qtd; end if;
  end if;
  update public.cofre_movimentos
     set status = case when p_aprovar then 'aprovado' else 'recusado' end,
         decidido_por = public.meu_membro(), decidido_em = now(), motivo_decisao = p_motivo
   where id = v.id;
  perform public.registrar_evento('cofre_movimentos', v.id::text, case when p_aprovar then 'aprovar' else 'recusar' end,
    jsonb_build_object('motivo',p_motivo));
end $$;

-- Anular (correção). Pendente: quem lançou pode cancelar o próprio. Aprovado: só cofre_aprovar.
create or replace function public.anular_movimento_cofre(p_mov uuid, p_motivo text)
returns void language plpgsql security definer set search_path = public as $$
declare v_cla uuid := public.exigir_modulo('cofre'); v public.cofre_movimentos;
begin
  if coalesce(btrim(p_motivo),'') = '' then raise exception 'informe o motivo'; end if;
  select * into v from public.cofre_movimentos where id = p_mov and cla_id = v_cla for update;
  if v.id is null then raise exception 'movimento não encontrado'; end if;
  if v.status not in ('pendente','aprovado') then raise exception 'movimento já encerrado'; end if;
  if not (public.tem_permissao('cofre_aprovar') or (v.status = 'pendente' and v.membro_id = public.meu_membro())) then
    raise exception 'sem permissão' using errcode = '42501';
  end if;
  update public.cofre_movimentos set status = 'anulado', decidido_por = public.meu_membro(),
         decidido_em = now(), motivo_decisao = p_motivo where id = v.id;
  perform public.registrar_evento('cofre_movimentos', v.id::text, 'anular', jsonb_build_object('motivo',p_motivo,'status_antes',v.status));
end $$;

-- Corrigir: anula o antigo e lança novo pendente apontando para ele.
create or replace function public.corrigir_movimento_cofre(p_mov uuid, p_item text, p_qtd integer, p_motivo text)
returns uuid language plpgsql security definer set search_path = public as $$
declare v_cla uuid := public.exigir_modulo('cofre','cofre_aprovar'); v public.cofre_movimentos; v_id uuid;
begin
  if coalesce(btrim(p_motivo),'') = '' then raise exception 'informe o motivo'; end if;
  select * into v from public.cofre_movimentos where id = p_mov and cla_id = v_cla for update;
  if v.id is null then raise exception 'movimento não encontrado'; end if;
  if v.status not in ('pendente','aprovado') then raise exception 'movimento já encerrado'; end if;
  update public.cofre_movimentos set status = 'anulado', decidido_por = public.meu_membro(),
         decidido_em = now(), motivo_decisao = 'corrigido: ' || p_motivo where id = v.id;
  insert into public.cofre_movimentos(cla_id, tipo, item, qtd, motivo, print_path, print_hash, membro_id, corrige_id)
  values (v_cla, v.tipo, btrim(coalesce(p_item, v.item)), coalesce(p_qtd, v.qtd), p_motivo, v.print_path, v.print_hash,
          public.meu_membro(), v.id)
  returning id into v_id;
  perform public.registrar_evento('cofre_movimentos', v_id::text, 'corrigir', jsonb_build_object('corrige',v.id,'motivo',p_motivo));
  return v_id;
end $$;

-- Conferência: p_itens = [{"item":"Pedra","qtd":1200}, ...]. Divergência = contado - saldo.
create or replace function public.registrar_conferencia(p_itens jsonb, p_print_path text default null,
  p_print_hash text default null, p_obs text default null)
returns uuid language plpgsql security definer set search_path = public as $$
declare v_cla uuid := public.exigir_modulo('cofre','cofre_conferir'); v_id uuid; v_rep boolean := false; v_div int;
begin
  if jsonb_typeof(p_itens) <> 'array' or jsonb_array_length(p_itens) = 0 then raise exception 'informe os itens contados'; end if;
  if exists (select 1 from jsonb_array_elements(p_itens) e
              where coalesce(btrim(e->>'item'),'') = '' or (e->>'qtd') !~ '^[0-9]{1,9}$') then
    raise exception 'item ou quantidade inválida';
  end if;
  if p_print_hash is not null then
    v_rep := exists (select 1 from public.cofre_conferencias where cla_id = v_cla and print_hash = p_print_hash);
  end if;
  insert into public.cofre_conferencias(cla_id, membro_id, print_path, print_hash, print_repetido, obs)
  values (v_cla, public.meu_membro(), p_print_path, p_print_hash, v_rep, p_obs) returning id into v_id;

  insert into public.cofre_conferencia_itens(cla_id, conferencia_id, item, item_chave, contado, saldo_sistema, divergencia)
  with contagem as (
    select lower(btrim(e->>'item')) chave, min(btrim(e->>'item')) item, sum((e->>'qtd')::bigint) contado
      from jsonb_array_elements(p_itens) e group by 1
  ), saldo as (
    select item_chave chave, (array_agg(item order by criado_em desc))[1] item,
           sum(case when tipo = 'deposito' then qtd else -qtd end)::bigint saldo
      from public.cofre_movimentos where cla_id = v_cla and status = 'aprovado' group by item_chave
  )
  select v_cla, v_id, coalesce(c.item, s.item), coalesce(c.chave, s.chave), c.contado, coalesce(s.saldo,0),
         c.contado - coalesce(s.saldo,0)
    from contagem c full join saldo s on s.chave = c.chave
   where c.chave is not null or s.saldo <> 0;

  select count(*) into v_div from public.cofre_conferencia_itens
   where conferencia_id = v_id and (divergencia is null or divergencia <> 0);
  update public.cofre_conferencias set total_divergencias = v_div where id = v_id;
  perform public.registrar_evento('cofre_conferencias', v_id::text, 'registrar',
    jsonb_build_object('divergencias',v_div,'print_repetido',v_rep));
  return v_id;
end $$;

create or replace function public.anular_conferencia(p_conferencia uuid, p_motivo text)
returns void language plpgsql security definer set search_path = public as $$
declare v_cla uuid := public.exigir_modulo('cofre','cofre_conferir');
begin
  if coalesce(btrim(p_motivo),'') = '' then raise exception 'informe o motivo'; end if;
  update public.cofre_conferencias set status = 'anulada', motivo_anulacao = p_motivo
   where id = p_conferencia and cla_id = v_cla and status = 'registrada';
  if not found then raise exception 'conferência não encontrada ou já anulada'; end if;
  perform public.registrar_evento('cofre_conferencias', p_conferencia::text, 'anular', jsonb_build_object('motivo',p_motivo));
end $$;

-- Pedido de craft
create or replace function public.pedir_craft(p_item text, p_qtd integer, p_motivo text default null)
returns uuid language plpgsql security definer set search_path = public as $$
declare v_cla uuid := public.exigir_modulo('cofre','cofre_registrar'); v_id uuid;
begin
  insert into public.pedidos_craft(cla_id, membro_id, item, qtd, motivo)
  values (v_cla, public.meu_membro(), btrim(p_item), p_qtd, nullif(btrim(p_motivo),'')) returning id into v_id;
  perform public.registrar_evento('pedidos_craft', v_id::text, 'pedir', jsonb_build_object('item',p_item,'qtd',p_qtd));
  return v_id;
end $$;

-- Status: aberto → aceito|recusado|cancelado; aceito → pronto|cancelado; pronto → entregue.
-- Quem pediu só pode cancelar o próprio; o resto exige cofre_aprovar.
create or replace function public.atualizar_craft(p_pedido uuid, p_status text, p_obs text default null)
returns void language plpgsql security definer set search_path = public as $$
declare v_cla uuid := public.exigir_modulo('cofre'); v public.pedidos_craft;
begin
  select * into v from public.pedidos_craft where id = p_pedido and cla_id = v_cla for update;
  if v.id is null then raise exception 'pedido não encontrado'; end if;
  if not ((v.status = 'aberto' and p_status in ('aceito','recusado','cancelado'))
       or (v.status = 'aceito' and p_status in ('pronto','cancelado'))
       or (v.status = 'pronto' and p_status = 'entregue')) then
    raise exception 'mudança de % para % não permitida', v.status, p_status;
  end if;
  if not (public.tem_permissao('cofre_aprovar')
          or (p_status = 'cancelado' and v.membro_id = public.meu_membro())) then
    raise exception 'sem permissão' using errcode = '42501';
  end if;
  update public.pedidos_craft set status = p_status, obs = coalesce(p_obs, obs), atualizado_em = now(),
         responsavel_id = case when p_status = 'aceito' then public.meu_membro() else responsavel_id end
   where id = v.id;
  perform public.registrar_evento('pedidos_craft', v.id::text, p_status, jsonb_build_object('antes',v.status,'obs',p_obs));
end $$;

-- ---------- EXECUÇÃO ----------
revoke execute on all functions in schema public from public, anon;
grant execute on function
  public.cofre_saldo(),
  public.registrar_movimento_cofre(text,text,integer,text,text,text),
  public.decidir_movimento_cofre(uuid,boolean,text),
  public.anular_movimento_cofre(uuid,text),
  public.corrigir_movimento_cofre(uuid,text,integer,text),
  public.registrar_conferencia(jsonb,text,text,text),
  public.anular_conferencia(uuid,text),
  public.pedir_craft(text,integer,text),
  public.atualizar_craft(uuid,text,text)
to authenticated;
revoke execute on function public.exigir_modulo(text,text), public.membro_do_cla(uuid,uuid) from authenticated;
do $$ begin
  if to_regprocedure('public.candidatar(text,text,text,text,text,uuid)') is not null then
    grant execute on function public.candidatar(text,text,text,text,text,uuid) to anon; end if;
  if to_regprocedure('public.vagas_abertas(text)') is not null then
    grant execute on function public.vagas_abertas(text) to anon; end if;
end $$;
