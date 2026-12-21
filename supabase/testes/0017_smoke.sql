-- Smoke test 0017 — Upkeep. Rodar inteiro (execute_sql ou psql): termina em ROLLBACK, não deixa dados.
-- Sucesso = última linha 'OK 0017 ...'. Qualquer 'FALHOU: ...' indica o caso quebrado.
begin;
-- ---------- FIXTURE COMUM (módulos 0010–0029) ----------
-- 2 clãs (A e B). Usuários fixos:
--   A1 líder supremo A · A2 Tesoureiro · A3 Membro · A4 seguidor (sem ficha) · A5 Vice-líder · A6 Recruta
--   B1 líder supremo B
-- Membros (fichas) com ids fixos aaaaaaaa-1111-... / bbbbbbbb-1111-...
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
grant execute on all functions in schema pg_temp to authenticated, anon;

insert into auth.users(id, email) values
 ('aaaaaaaa-0000-0000-0000-000000000001','a1@t.dev'), ('aaaaaaaa-0000-0000-0000-000000000002','a2@t.dev'),
 ('aaaaaaaa-0000-0000-0000-000000000003','a3@t.dev'), ('aaaaaaaa-0000-0000-0000-000000000004','a4@t.dev'),
 ('aaaaaaaa-0000-0000-0000-000000000005','a5@t.dev'), ('aaaaaaaa-0000-0000-0000-000000000006','a6@t.dev'),
 ('bbbbbbbb-0000-0000-0000-000000000001','b1@t.dev');

create temp table t_cla as
  select public.criar_cla('teste-smoke-a','Clã A','TA',null) as a, public.criar_cla('teste-smoke-b','Clã B','TB',null) as b;
grant select on t_cla to authenticated, anon;
create temp table t_ids(k text primary key, v uuid);
grant select, insert on t_ids to authenticated, anon;

insert into public.perfis(user_id, cla_id, display_name, papel)
select u, case when u::text like 'aaaa%' then (select a from t_cla) else (select b from t_cla) end, 'x',
       case when u = 'aaaaaaaa-0000-0000-0000-000000000004' then 'seguidor' else 'membro' end
  from unnest(array['aaaaaaaa-0000-0000-0000-000000000001','aaaaaaaa-0000-0000-0000-000000000002',
                    'aaaaaaaa-0000-0000-0000-000000000003','aaaaaaaa-0000-0000-0000-000000000004',
                    'aaaaaaaa-0000-0000-0000-000000000005','aaaaaaaa-0000-0000-0000-000000000006',
                    'bbbbbbbb-0000-0000-0000-000000000001']::uuid[]) u;

insert into public.membros(id, cla_id, user_id, id_oxide, nick, patente_id, status, lider_supremo)
select m.id::uuid, c.cla, m.u::uuid, m.ox, m.nick,
       (select id from public.patentes p where p.cla_id = c.cla and p.nome = m.pat), 'ativo', m.sup
  from (values
    ('aaaaaaaa-1111-0000-0000-000000000001','aaaaaaaa-0000-0000-0000-000000000001','10000001','LiderA','Líder',true,'a'),
    ('aaaaaaaa-1111-0000-0000-000000000002','aaaaaaaa-0000-0000-0000-000000000002','10000002','Tesoura','Tesoureiro',false,'a'),
    ('aaaaaaaa-1111-0000-0000-000000000003','aaaaaaaa-0000-0000-0000-000000000003','10000003','Comum','Membro',false,'a'),
    ('aaaaaaaa-1111-0000-0000-000000000005','aaaaaaaa-0000-0000-0000-000000000005','10000005','Vice','Vice-líder',false,'a'),
    ('aaaaaaaa-1111-0000-0000-000000000006','aaaaaaaa-0000-0000-0000-000000000006','10000006','Recruta','Recruta',false,'a'),
    ('aaaaaaaa-1111-0000-0000-000000000007',null,'10000007','AltSemLogin','Recruta',false,'a'),
    ('bbbbbbbb-1111-0000-0000-000000000001','bbbbbbbb-0000-0000-0000-000000000001','20000001','LiderB','Líder',true,'b')
  ) m(id,u,ox,nick,pat,sup,cl)
  cross join lateral (select case m.cl when 'a' then (select a from t_cla) else (select b from t_cla) end as cla) c;

set local role authenticated;
-- ---------- FIM DO FIXTURE ----------

-- ===== 0017 UPKEEP =====
select pg_temp.como('aaaaaaaa-0000-0000-0000-000000000003');
select pg_temp.espera_erro($$select public.definir_meta_upkeep('Pedra', 5000, 'semana')$$, 'sem permissão');
-- A2 Tesoureiro (upkeep_gerenciar) define meta
select pg_temp.como('aaaaaaaa-0000-0000-0000-000000000002');
insert into t_ids select 'm1', public.definir_meta_upkeep('Pedra', 5000, 'semana');
select pg_temp.espera_erro($$select public.definir_meta_upkeep('Metal', 10, 'ano')$$, 'período');
-- A3 contribui 1000; A3 não aprova; A2 aprova
select pg_temp.como('aaaaaaaa-0000-0000-0000-000000000003');
insert into t_ids select 'c1', public.contribuir_upkeep((select v from t_ids where k='m1'), 1000, null, 'p/u.png', 'hU');
insert into t_ids select 'c2', public.contribuir_upkeep((select v from t_ids where k='m1'), 300);
select pg_temp.espera_erro(format('select public.decidir_upkeep(%L,true)', (select v from t_ids where k='c1')), 'sem permissão');
select pg_temp.checa((select pendente from public.upkeep_situacao()) = 1300 and (select feito from public.upkeep_situacao()) = 0, 'pendente não conta');
-- autor cancela a própria pendente
select public.anular_upkeep((select v from t_ids where k='c2'), 'lancei duplicado');
select pg_temp.como('aaaaaaaa-0000-0000-0000-000000000002');
select public.decidir_upkeep((select v from t_ids where k='c1'), true);
select pg_temp.checa((select feito from public.upkeep_situacao()) = 1000 and (select falta from public.upkeep_situacao()) = 4000, 'feito 1000 falta 4000');
-- quem lançou não aprova a própria
insert into t_ids select 'c3', public.contribuir_upkeep((select v from t_ids where k='m1'), 50);
select pg_temp.espera_erro(format('select public.decidir_upkeep(%L,true)', (select v from t_ids where k='c3')), 'própria');
-- nova meta do mesmo recurso substitui (manual); contribuição em meta encerrada falha
insert into t_ids select 'm2', public.definir_meta_upkeep('pedra', 6000, 'semana');
select pg_temp.checa((select count(*) from public.upkeep_metas where ativa) = 1, 'uma meta ativa por recurso');
select pg_temp.checa((select substitui_id from public.upkeep_metas where id = (select v from t_ids where k='m2')) = (select v from t_ids where k='m1'), 'substitui_id');
select pg_temp.espera_erro(format('select public.contribuir_upkeep(%L,10)', (select v from t_ids where k='m1')), 'encerrada');
-- seguidor e B
select pg_temp.como('aaaaaaaa-0000-0000-0000-000000000004');
select pg_temp.checa((select count(*) from public.upkeep_metas) = 0, 'seguidor não vê');
select pg_temp.espera_erro($$select * from public.upkeep_situacao()$$, 'sem acesso');
select pg_temp.como('bbbbbbbb-0000-0000-0000-000000000001');
select pg_temp.checa((select count(*) from public.upkeep_metas) + (select count(*) from public.upkeep_contribuicoes) + (select count(*) from public.upkeep_situacao()) = 0, 'B isolado');
select pg_temp.espera_erro(format('select public.contribuir_upkeep(%L,10)', (select v from t_ids where k='m2')), 'não encontrada');
select pg_temp.espera_erro(format('select public.decidir_upkeep(%L,true)', (select v from t_ids where k='c3')), 'não encontrada');
-- anular aprovada: só upkeep_gerenciar
select pg_temp.como('aaaaaaaa-0000-0000-0000-000000000003');
select pg_temp.espera_erro(format('select public.anular_upkeep(%L,%L)', (select v from t_ids where k='c1'), 'x'), 'sem permissão');
select pg_temp.como('aaaaaaaa-0000-0000-0000-000000000001');
select public.anular_upkeep((select v from t_ids where k='c1'), 'print falso');
-- nada apagável
select pg_temp.espera_erro($$delete from public.upkeep_metas$$, 'permission denied');
select pg_temp.espera_erro($$delete from public.upkeep_contribuicoes$$, 'permission denied');
select pg_temp.espera_erro($$update public.upkeep_metas set quantidade = 1$$, 'permission denied');
select pg_temp.espera_erro($$select public.upkeep_inicio_periodo('dia')$$, 'permission denied');
-- módulo desligado
reset role;
update public.clas set config = jsonb_set(config, '{modulos,upkeep}', 'false') where id = (select a from t_cla);
set local role authenticated;
select pg_temp.espera_erro($$select public.definir_meta_upkeep('Pedra', 1, 'dia')$$, 'desligado');
select pg_temp.checa((select count(*) from public.upkeep_metas) = 0, 'desligado esconde');
reset role;
update public.clas set config = jsonb_set(config, '{modulos,upkeep}', 'true') where id = (select a from t_cla);
set local role authenticated;
select 'OK 0017 upkeep' as resultado;
rollback;
