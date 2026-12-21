-- Smoke test 0015 — Clan Battle. Rodar inteiro (execute_sql ou psql): termina em ROLLBACK, não deixa dados.
-- Sucesso = última linha 'OK 0015 ...'. Qualquer 'FALHOU: ...' indica o caso quebrado.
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

-- ===== 0015 CLAN BATTLE =====
select pg_temp.como('aaaaaaaa-0000-0000-0000-000000000003');
select pg_temp.espera_erro($$select public.registrar_batalha(now(),'Rival','vitoria','[]')$$, 'sem permissão');
select pg_temp.como('aaaaaaaa-0000-0000-0000-000000000005');
insert into t_ids select 'bt1', public.registrar_batalha(now() - interval '1 day', 'Clã Rival', 'vitoria',
  '[{"membro_id":"aaaaaaaa-1111-0000-0000-000000000002","pontos":120,"recompensa":"AK"},{"membro_id":"aaaaaaaa-1111-0000-0000-000000000003","pontos":80}]'::jsonb,
  null, 'p/b.png', 'hB');
select pg_temp.espera_erro($$select public.registrar_batalha(now(),'X','vitoria','[{"membro_id":"bbbbbbbb-1111-0000-0000-000000000001","pontos":1}]')$$, 'inválidos');
select pg_temp.espera_erro($$select public.registrar_batalha(now(),'X','ganhou','[]')$$, 'check');
-- ranking
select pg_temp.checa((select pontos from public.battle_ranking() where nick = 'Tesoura') = 120, 'ranking 120');
-- correção: nova com p_corrige; antiga sai do ranking
insert into t_ids select 'bt2', public.registrar_batalha(now() - interval '1 day', 'Clã Rival', 'vitoria',
  '[{"membro_id":"aaaaaaaa-1111-0000-0000-000000000002","pontos":100}]'::jsonb, 'corrigido', 'p/b.png', 'hB', (select v from t_ids where k='bt1'));
select pg_temp.checa((select status from public.batalhas where id = (select v from t_ids where k='bt1')) = 'anulada', 'antiga anulada');
select pg_temp.checa((select pontos from public.battle_ranking() where nick = 'Tesoura') = 100, 'ranking corrigido 100');
select pg_temp.checa(not exists (select 1 from public.battle_ranking() where nick = 'Comum'), 'Comum saiu do ranking');
select pg_temp.checa(not (select print_repetido from public.batalhas where id = (select v from t_ids where k='bt2')), 'correção com mesmo print não é repetição');
-- membro comum vê ranking, seguidor não
select pg_temp.como('aaaaaaaa-0000-0000-0000-000000000003');
select pg_temp.checa((select count(*) from public.battle_ranking()) = 1, 'membro vê ranking');
select pg_temp.como('aaaaaaaa-0000-0000-0000-000000000004');
select pg_temp.espera_erro($$select * from public.battle_ranking()$$, 'sem acesso');
select pg_temp.checa((select count(*) from public.batalhas) = 0, 'seguidor não vê');
-- B isolado
select pg_temp.como('bbbbbbbb-0000-0000-0000-000000000001');
select pg_temp.checa((select count(*) from public.batalhas) + (select count(*) from public.batalha_pontos) + (select count(*) from public.battle_ranking()) = 0, 'B isolado');
select pg_temp.espera_erro(format('select public.anular_batalha(%L,%L)', (select v from t_ids where k='bt2'), 'x'), 'não encontrada');
-- anular
select pg_temp.como('aaaaaaaa-0000-0000-0000-000000000001');
select public.anular_batalha((select v from t_ids where k='bt2'), 'não valeu');
select pg_temp.checa((select count(*) from public.battle_ranking()) = 0, 'ranking vazio após anular');
-- nada apagável
select pg_temp.espera_erro($$delete from public.batalhas$$, 'permission denied');
select pg_temp.espera_erro($$delete from public.batalha_pontos$$, 'permission denied');
select pg_temp.espera_erro($$update public.batalha_pontos set pontos = 999$$, 'permission denied');
-- módulo desligado
reset role;
update public.clas set config = jsonb_set(config, '{modulos,battle}', 'false') where id = (select a from t_cla);
set local role authenticated;
select pg_temp.espera_erro($$select public.registrar_batalha(now(),'X','vitoria','[]')$$, 'desligado');
select pg_temp.espera_erro($$select * from public.battle_ranking()$$, 'desligado');
reset role;
update public.clas set config = jsonb_set(config, '{modulos,battle}', 'true') where id = (select a from t_cla);
set local role authenticated;
select 'OK 0015 battle' as resultado;
rollback;
