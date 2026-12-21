-- Smoke test 0008 — rodar inteiro (psql ou execute_sql): termina em ROLLBACK, não deixa dados.
-- Sucesso = última linha 'OK 0008'. Qualquer 'FALHOU: ...' (RAISE EXCEPTION) indica o caso quebrado.
begin;
-- ---------- FIXTURE NÚCLEO (0001–0009) ----------
-- Clã A: A1 líder supremo · A2 Oficial · A3 Membro · A4 seguidor · A5 Vice-líder · A6 Recruta · A7 seguidor
-- Clã B: B1 líder supremo · B2 Membro.  Fichas: aaaaaaaa-1111-...-00N / bbbbbbbb-1111-...-00N
create function pg_temp.espera_erro(p_sql text, p_trecho text) returns void language plpgsql as $f$
begin
  begin
    execute p_sql;
  exception when others then
    if p_trecho is null or sqlerrm ilike '%' || p_trecho || '%' then return; end if;
    raise exception 'FALHOU: [%] erro diferente: %', p_sql, sqlerrm;
  end;
  raise exception 'FALHOU: [%] deveria dar erro (%)', p_sql, p_trecho;
end $f$;
create function pg_temp.checa(p_ok boolean, p_msg text) returns void language plpgsql as $f$
begin if not coalesce(p_ok, false) then raise exception 'FALHOU: %', p_msg; end if; end $f$;
create function pg_temp.como(p_user text) returns void language sql as $f$
  select set_config('request.jwt.claims', json_build_object('sub', p_user, 'role', 'authenticated')::text, true);
$f$;
-- FKs sem índice (nas tabelas pedidas) — vazio = ok
create function pg_temp.fk_sem_indice(p_tabelas text[]) returns text language sql as $f$
  select string_agg(c.conrelid::regclass || '.' || c.conname, ', ') from pg_constraint c
   where c.contype = 'f' and c.connamespace = 'public'::regnamespace
     and c.conrelid::regclass::text = any (select 'public.' || t from unnest(p_tabelas) t union select t from unnest(p_tabelas) t)
     and not exists (select 1 from pg_index i where i.indrelid = c.conrelid
                       and (i.indkey::int2[])[0:array_length(c.conkey,1)-1] @> c.conkey
                       and (i.indkey::int2[])[0:array_length(c.conkey,1)-1] <@ c.conkey)
$f$;
grant execute on all functions in schema pg_temp to authenticated, anon;

insert into auth.users(id, email) select u::uuid, u || '@t.dev' from unnest(array[
 'aaaaaaaa-0000-0000-0000-000000000001','aaaaaaaa-0000-0000-0000-000000000002','aaaaaaaa-0000-0000-0000-000000000003',
 'aaaaaaaa-0000-0000-0000-000000000004','aaaaaaaa-0000-0000-0000-000000000005','aaaaaaaa-0000-0000-0000-000000000006',
 'aaaaaaaa-0000-0000-0000-000000000007','bbbbbbbb-0000-0000-0000-000000000001','bbbbbbbb-0000-0000-0000-000000000002']) u;

create temp table t_cla as
  select public.criar_cla('teste-nucleo-a','Clã A','TA',null) as a, public.criar_cla('teste-nucleo-b','Clã B','TB',null) as b;
grant select on t_cla to authenticated, anon;
create temp table t_ids(k text primary key, v uuid);
grant select, insert, update on t_ids to authenticated, anon;

insert into public.perfis(user_id, cla_id, display_name, papel)
select u.id, case when u.id::text like 'aaaa%' then (select a from t_cla) else (select b from t_cla) end, 'x',
       case when u.id::text in ('aaaaaaaa-0000-0000-0000-000000000004','aaaaaaaa-0000-0000-0000-000000000007') then 'seguidor' else 'membro' end
  from auth.users u where u.email like '%@t.dev';

insert into public.membros(id, cla_id, user_id, id_oxide, nick, patente_id, status, grupo, lider_supremo, entrou_em)
select m.id::uuid, c.cla, m.u::uuid, m.ox, m.nick,
       (select id from public.patentes p where p.cla_id = c.cla and p.nome = m.pat), 'ativo', m.grupo, m.sup, current_date - 30
  from (values
    ('aaaaaaaa-1111-0000-0000-000000000001','aaaaaaaa-0000-0000-0000-000000000001','10000001','LiderA','Líder',true,'elite','a'),
    ('aaaaaaaa-1111-0000-0000-000000000002','aaaaaaaa-0000-0000-0000-000000000002','10000002','Oficial','Oficial',false,'elite','a'),
    ('aaaaaaaa-1111-0000-0000-000000000003','aaaaaaaa-0000-0000-0000-000000000003','10000003','Comum','Membro',false,'casual','a'),
    ('aaaaaaaa-1111-0000-0000-000000000005','aaaaaaaa-0000-0000-0000-000000000005','10000005','Vice','Vice-líder',false,'elite','a'),
    ('aaaaaaaa-1111-0000-0000-000000000006','aaaaaaaa-0000-0000-0000-000000000006','10000006','Recruta','Recruta',false,'casual','a'),
    ('bbbbbbbb-1111-0000-0000-000000000001','bbbbbbbb-0000-0000-0000-000000000001','20000001','LiderB','Líder',true,'elite','b'),
    ('bbbbbbbb-1111-0000-0000-000000000002','bbbbbbbb-0000-0000-0000-000000000002','20000002','ComumB','Membro',false,'casual','b')
  ) m(id,u,ox,nick,pat,sup,grupo,cl)
  cross join lateral (select case m.cl when 'a' then (select a from t_cla) else (select b from t_cla) end as cla) c;

set local role authenticated;
-- ---------- FIM DO FIXTURE ----------

-- ===== 0008 FILA DO LÍDER =====
reset role;
select public.semear_recursos_padrao((select a from t_cla));
insert into t_ids select 'madeira', id from public.recursos where cla_id = (select a from t_cla) and chave = 'madeira';
set local role authenticated;
-- A3 e A6 lançam entregas; A2 (oficial) lança a própria; A4 pede entrada
select pg_temp.como('aaaaaaaa-0000-0000-0000-000000000003');
insert into t_ids select 'e3', public.registrar_entrega(jsonb_build_array(jsonb_build_object('recurso_id',(select v from t_ids where k='madeira'),'qtd',100)));
select pg_temp.como('aaaaaaaa-0000-0000-0000-000000000006');
insert into t_ids select 'e6', public.registrar_entrega(jsonb_build_array(jsonb_build_object('recurso_id',(select v from t_ids where k='madeira'),'qtd',5)), null, repeat('cd',32));
insert into t_ids select 'e6b', public.registrar_entrega(jsonb_build_array(jsonb_build_object('recurso_id',(select v from t_ids where k='madeira'),'qtd',6)), null, repeat('cd',32));
select pg_temp.como('aaaaaaaa-0000-0000-0000-000000000002');
insert into t_ids select 'e2', public.registrar_entrega(jsonb_build_array(jsonb_build_object('recurso_id',(select v from t_ids where k='madeira'),'qtd',7)));
create temp table t_cod as select public.gerar_codigo_entrada() c;
grant select on t_cod to authenticated;
select pg_temp.como('aaaaaaaa-0000-0000-0000-000000000004');
insert into t_ids select 'ped', public.pedir_promocao((select c from t_cod), '30000004', 'Novo');
-- B: uma entrega pendente (não pode aparecer para A)
select pg_temp.como('bbbbbbbb-0000-0000-0000-000000000002');
reset role;
select public.semear_recursos_padrao((select b from t_cla));
set local role authenticated;
select public.registrar_entrega(jsonb_build_array(jsonb_build_object('recurso_id',
  (select id from public.recursos where chave = 'madeira'),'qtd',1)));

-- oficial: vê pedido + entregas dos outros, não a própria
select pg_temp.como('aaaaaaaa-0000-0000-0000-000000000002');
create temp table t_f as select * from public.fila_lider();
select pg_temp.checa((select count(*) from t_f where area = 'promocao' and ref_id = (select v from t_ids where k='ped')) = 1, 'oficial vê pedido de entrada');
select pg_temp.checa((select count(*) from t_f where area = 'entrega') = 3, 'oficial vê 3 entregas (não a própria)');
select pg_temp.checa(not exists (select 1 from t_f where ref_id = (select v from t_ids where k='e2')), 'própria entrega fora da fila');
select pg_temp.checa((select detalhe ilike '%print repetido%' from t_f where ref_id = (select v from t_ids where k='e6b')), 'print repetido marcado na fila');
select pg_temp.checa((select titulo from t_f where ref_id = (select v from t_ids where k='e3')) = 'Entrega: 100 Madeira', 'título da entrega');
select pg_temp.checa((select bool_and(a.criado_em <= b.criado_em) from (select criado_em, row_number() over () rn from public.fila_lider()) a
  join (select criado_em, row_number() over () rn from public.fila_lider()) b on b.rn = a.rn + 1), 'fila em ordem de chegada');
drop table t_f;
-- líder supremo vê também a entrega do oficial
select pg_temp.como('aaaaaaaa-0000-0000-0000-000000000001');
select pg_temp.checa((select count(*) from public.fila_lider() where area = 'entrega') = 4, 'supremo vê as 4 de A');
-- membro comum, seguidor: fila vazia; B só vê a de B
select pg_temp.como('aaaaaaaa-0000-0000-0000-000000000003');
select pg_temp.checa((select count(*) from public.fila_lider()) = 0, 'membro comum: fila vazia');
select pg_temp.como('aaaaaaaa-0000-0000-0000-000000000004');
select pg_temp.checa((select count(*) from public.fila_lider()) = 0, 'seguidor: fila vazia');
select pg_temp.como('bbbbbbbb-0000-0000-0000-000000000001');
select pg_temp.checa((select count(*) from public.fila_lider()) = 1, 'B só vê a própria fila');

-- módulos (0029) entram na fila se existirem
select pg_temp.como('aaaaaaaa-0000-0000-0000-000000000003');
do $$ begin
  if to_regprocedure('public.registrar_movimento_cofre(text,text,integer,text,text,text)') is not null then
    perform public.registrar_movimento_cofre('deposito','Pedra',10);
    perform pg_temp.como('aaaaaaaa-0000-0000-0000-000000000001');
    perform pg_temp.checa(exists (select 1 from public.fila_lider() where area = 'cofre_movimento'), 'fila inclui pendências dos módulos');
  end if;
end $$;

-- ponto de extensão: qualquer public.pendencias_*() com o mesmo formato entra; formato errado é ignorado
reset role;
create function public.pendencias_teste_ext()
returns table(area text, ref_id uuid, titulo text, detalhe text, membro_id uuid, nick text, criado_em timestamptz)
language sql stable security definer set search_path = public as $f$
  select 'teste_ext', gen_random_uuid(), 'Extensão', null::text, null::uuid, null::text, now() - interval '1 day'
   where public.sou_membro() and public.tem_permissao('config_cla')
$f$;
create function public.pendencias_formato_errado() returns table(x int) language sql stable security definer as $f$ select 1 $f$;
create function public.pendencias_invoker()
returns table(area text, ref_id uuid, titulo text, detalhe text, membro_id uuid, nick text, criado_em timestamptz)
language sql stable as $f$ select 'invoker', gen_random_uuid(), 'x', null::text, null::uuid, null::text, now() $f$;
grant execute on function public.pendencias_teste_ext(), public.pendencias_formato_errado(), public.pendencias_invoker() to authenticated;
set local role authenticated;
select pg_temp.como('aaaaaaaa-0000-0000-0000-000000000001');
select pg_temp.checa((select area from public.fila_lider() limit 1) = 'teste_ext', 'extensão entra e ordena por criado_em');
select pg_temp.checa(not exists (select 1 from public.fila_lider() where area = 'invoker'), 'função não security definer é ignorada');
select pg_temp.como('aaaaaaaa-0000-0000-0000-000000000002');
select pg_temp.checa(not exists (select 1 from public.fila_lider() where area = 'teste_ext'), 'extensão filtra pela própria permissão');
-- anon não chama
set local role anon;
select set_config('request.jwt.claims', '{"role":"anon"}', true);
select pg_temp.espera_erro($$select * from public.fila_lider()$$, 'permission denied');
set local role authenticated;
select 'OK 0008' as resultado;
rollback;
