-- Smoke test 0014 — Defesa. Rodar inteiro (execute_sql ou psql): termina em ROLLBACK, não deixa dados.
-- Sucesso = última linha 'OK 0014 ...'. Qualquer 'FALHOU: ...' indica o caso quebrado.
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

-- ===== 0014 DEFESA =====
select pg_temp.como('aaaaaaaa-0000-0000-0000-000000000003');
select pg_temp.espera_erro($$select public.criar_plantao('aaaaaaaa-1111-0000-0000-000000000003', now(), now() + interval '2 hours')$$, 'sem permissão');
select pg_temp.como('aaaaaaaa-0000-0000-0000-000000000005');
insert into t_ids select 'pl1', public.criar_plantao('aaaaaaaa-1111-0000-0000-000000000003', now(), now() + interval '2 hours', 'noite');
select pg_temp.espera_erro($$select public.criar_plantao('aaaaaaaa-1111-0000-0000-000000000003', now() + interval '1 hour', now() + interval '3 hours')$$, 'já tem plantão');
select pg_temp.espera_erro($$select public.criar_plantao('aaaaaaaa-1111-0000-0000-000000000002', now(), now() + interval '30 hours')$$, 'check');
select pg_temp.espera_erro($$select public.criar_plantao('bbbbbbbb-1111-0000-0000-000000000001', now(), now() + interval '1 hour')$$, 'não é do clã');
insert into t_ids select 'rd1', public.registrar_raid_defesa('sofrida', now() - interval '1 hour', 'Clã Rival', 'derrota', 'perdemos o cofre 2', 'p/r.png', 'hR');
select pg_temp.espera_erro($$select public.registrar_raid_defesa('empate', now(), 'X', 'derrota')$$, 'check');
-- presença
select public.registrar_presenca_defesa('aaaaaaaa-1111-0000-0000-000000000003', true, (select v from t_ids where k='pl1'));
select public.registrar_presenca_defesa('aaaaaaaa-1111-0000-0000-000000000003', false, (select v from t_ids where k='pl1'), null, 'dormiu');
select pg_temp.checa((select count(*) from public.presencas) = 1 and not (select presente from public.presencas), 'presença sobrescrita sem duplicar');
select public.registrar_presenca_defesa('aaaaaaaa-1111-0000-0000-000000000002', true, null, (select v from t_ids where k='rd1'));
select pg_temp.espera_erro(format('select public.registrar_presenca_defesa(%L,true,%L,%L)', 'aaaaaaaa-1111-0000-0000-000000000002', (select v from t_ids where k='pl1'), (select v from t_ids where k='rd1')), 'OU');
-- membro comum vê escala, seguidor não
select pg_temp.como('aaaaaaaa-0000-0000-0000-000000000003');
select pg_temp.checa((select count(*) from public.plantoes) = 1 and (select count(*) from public.raids_registro) = 1, 'membro vê defesa');
select pg_temp.espera_erro(format('select public.registrar_presenca_defesa(%L,true,%L)', 'aaaaaaaa-1111-0000-0000-000000000003', (select v from t_ids where k='pl1')), 'sem permissão');
select pg_temp.como('aaaaaaaa-0000-0000-0000-000000000004');
select pg_temp.checa((select count(*) from public.plantoes) = 0, 'seguidor não vê');
-- B isolado
select pg_temp.como('bbbbbbbb-0000-0000-0000-000000000001');
select pg_temp.checa((select count(*) from public.plantoes) + (select count(*) from public.raids_registro) + (select count(*) from public.presencas) = 0, 'B isolado');
select pg_temp.espera_erro(format('select public.anular_raid_defesa(%L,%L)', (select v from t_ids where k='rd1'), 'x'), 'não encontrada');
select pg_temp.espera_erro(format('select public.registrar_presenca_defesa(%L,true,%L)', 'bbbbbbbb-1111-0000-0000-000000000001', (select v from t_ids where k='pl1')), 'não encontrado');
-- cancelar/anular
select pg_temp.como('aaaaaaaa-0000-0000-0000-000000000001');
select public.cancelar_plantao((select v from t_ids where k='pl1'), 'trocou turno');
select public.anular_raid_defesa((select v from t_ids where k='rd1'), 'lançada errada');
select pg_temp.checa((select count(*) from public.raids_registro where anulada) = 1, 'raid anulada fica no histórico');
-- depois de cancelado, pode escalar de novo no mesmo horário
insert into t_ids select 'pl2', public.criar_plantao('aaaaaaaa-1111-0000-0000-000000000003', now(), now() + interval '2 hours');
-- nada apagável
select pg_temp.espera_erro($$delete from public.plantoes$$, 'permission denied');
select pg_temp.espera_erro($$delete from public.raids_registro$$, 'permission denied');
select pg_temp.espera_erro($$delete from public.presencas$$, 'permission denied');
-- módulo desligado
reset role;
update public.clas set config = jsonb_set(config, '{modulos,defesa}', 'false') where id = (select a from t_cla);
set local role authenticated;
select pg_temp.espera_erro($$select public.registrar_raid_defesa('feita', now(), 'X', 'vitoria')$$, 'desligado');
select pg_temp.checa((select count(*) from public.plantoes) = 0, 'desligado esconde');
reset role;
update public.clas set config = jsonb_set(config, '{modulos,defesa}', 'true') where id = (select a from t_cla);
set local role authenticated;
select 'OK 0014 defesa' as resultado;
rollback;
