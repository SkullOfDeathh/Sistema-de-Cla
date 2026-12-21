-- Smoke test 0011 — Loot de raid. Rodar inteiro (execute_sql ou psql): termina em ROLLBACK, não deixa dados.
-- Sucesso = última linha 'OK 0011 ...'. Qualquer 'FALHOU: ...' indica o caso quebrado.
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

-- ===== 0011 LOOT =====
-- A2 Tesoureiro não tem loot_registrar
select pg_temp.como('aaaaaaaa-0000-0000-0000-000000000002');
select pg_temp.espera_erro($$select public.registrar_loot(current_date,'Base X',array['aaaaaaaa-1111-0000-0000-000000000002']::uuid[],'[{"item":"C4","qtd":2}]')$$, 'sem permissão');
-- A5 Vice registra loot com A2 e A3
select pg_temp.como('aaaaaaaa-0000-0000-0000-000000000005');
insert into t_ids select 'raid1', public.registrar_loot(current_date, 'Base X',
  array['aaaaaaaa-1111-0000-0000-000000000002','aaaaaaaa-1111-0000-0000-000000000003']::uuid[],
  '[{"item":"C4","qtd":4},{"item":"Enxofre","qtd":1000}]'::jsonb, 'p/l.png', 'hL');
-- participante de outro clã → erro
select pg_temp.espera_erro($$select public.registrar_loot(current_date,'Y',array['bbbbbbbb-1111-0000-0000-000000000001']::uuid[],'[{"item":"C4","qtd":1}]')$$, 'não é membro');
-- itens inválidos
select pg_temp.espera_erro($$select public.registrar_loot(current_date,'Y',array['aaaaaaaa-1111-0000-0000-000000000003']::uuid[],'[{"item":"C4","qtd":0}]')$$, 'inválida');
-- divisão maior que o loot → erro
select pg_temp.espera_erro(format($q$select public.dividir_loot(%L, '[{"membro_id":"aaaaaaaa-1111-0000-0000-000000000002","item":"C4","qtd":5}]')$q$, (select v from t_ids where k='raid1')), 'maior que o loot');
-- divisão para não participante → erro
select pg_temp.espera_erro(format($q$select public.dividir_loot(%L, '[{"membro_id":"aaaaaaaa-1111-0000-0000-000000000001","item":"C4","qtd":1}]')$q$, (select v from t_ids where k='raid1')), 'não participou');
-- aprovar sem divisão → erro (quem aprova: A1 líder)
select pg_temp.como('aaaaaaaa-0000-0000-0000-000000000001');
select pg_temp.espera_erro(format('select public.decidir_loot(%L,true)', (select v from t_ids where k='raid1')), 'divisão');
-- divisão v1 e v2 (v2 vale)
select pg_temp.como('aaaaaaaa-0000-0000-0000-000000000005');
select pg_temp.checa(public.dividir_loot((select v from t_ids where k='raid1'),
  '[{"membro_id":"aaaaaaaa-1111-0000-0000-000000000002","item":"C4","qtd":2},{"membro_id":"aaaaaaaa-1111-0000-0000-000000000003","item":"c4","qtd":2}]') = 1, 'versão 1');
select pg_temp.checa(public.dividir_loot((select v from t_ids where k='raid1'),
  '[{"membro_id":"aaaaaaaa-1111-0000-0000-000000000002","item":"C4","qtd":3},{"membro_id":"aaaaaaaa-1111-0000-0000-000000000003","item":"Enxofre","qtd":1000}]') = 2, 'versão 2');
select pg_temp.checa((select count(*) from public.loot_divisao_atual where raid_id = (select v from t_ids where k='raid1')) = 2, 'divisão atual = v2');
select pg_temp.checa((select count(*) from public.raids_loot_divisao) = 4, 'histórico das versões preservado');
-- quem lançou não aprova
select pg_temp.espera_erro(format('select public.decidir_loot(%L,true)', (select v from t_ids where k='raid1')), 'próprio');
-- A3 membro comum vê o loot, mas não aprova
select pg_temp.como('aaaaaaaa-0000-0000-0000-000000000003');
select pg_temp.checa((select count(*) from public.raids_loot) = 1, 'membro vê loot');
select pg_temp.espera_erro(format('select public.decidir_loot(%L,true)', (select v from t_ids where k='raid1')), 'sem permissão');
-- seguidor não vê
select pg_temp.como('aaaaaaaa-0000-0000-0000-000000000004');
select pg_temp.checa((select count(*) from public.raids_loot) = 0, 'seguidor não vê loot');
-- B isolado
select pg_temp.como('bbbbbbbb-0000-0000-0000-000000000001');
select pg_temp.checa((select count(*) from public.raids_loot) + (select count(*) from public.raids_loot_divisao) + (select count(*) from public.raids_loot_itens) = 0, 'B não vê loot de A');
select pg_temp.espera_erro(format('select public.decidir_loot(%L,true)', (select v from t_ids where k='raid1')), 'não encontrada');
-- A1 aprova
select pg_temp.como('aaaaaaaa-0000-0000-0000-000000000001');
select public.decidir_loot((select v from t_ids where k='raid1'), true, 'ok');
select pg_temp.espera_erro(format($q$select public.dividir_loot(%L, '[{"membro_id":"aaaaaaaa-1111-0000-0000-000000000002","item":"C4","qtd":1}]')$q$, (select v from t_ids where k='raid1')), 'não está pendente');
-- correção: nova raid com p_corrige anula a antiga
select pg_temp.como('aaaaaaaa-0000-0000-0000-000000000005');
insert into t_ids select 'raid2', public.registrar_loot(current_date, 'Base X (corrigida)',
  array['aaaaaaaa-1111-0000-0000-000000000002']::uuid[], '[{"item":"C4","qtd":5}]'::jsonb, null, 'hL', null, (select v from t_ids where k='raid1'));
select pg_temp.checa((select status from public.raids_loot where id = (select v from t_ids where k='raid1')) = 'anulado', 'raid antiga anulada');
select pg_temp.checa((select print_repetido from public.raids_loot where id = (select v from t_ids where k='raid2')), 'print repetido');
-- nada apagável
select pg_temp.espera_erro($$delete from public.raids_loot$$, 'permission denied');
select pg_temp.espera_erro($$delete from public.raids_loot_divisao$$, 'permission denied');
select pg_temp.espera_erro($$update public.raids_loot set status='aprovado'$$, 'permission denied');
-- módulo desligado
reset role;
update public.clas set config = jsonb_set(config, '{modulos,loot}', 'false') where id = (select a from t_cla);
set local role authenticated;
select pg_temp.espera_erro($$select public.registrar_loot(current_date,'Z',array['aaaaaaaa-1111-0000-0000-000000000002']::uuid[],'[{"item":"C4","qtd":1}]')$$, 'desligado');
select pg_temp.checa((select count(*) from public.raids_loot) = 0, 'desligado esconde loot');
reset role;
update public.clas set config = jsonb_set(config, '{modulos,loot}', 'true') where id = (select a from t_cla);
set local role authenticated;
select 'OK 0011 loot' as resultado;
rollback;
