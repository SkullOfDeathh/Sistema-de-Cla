-- Smoke test 0012 — Calendário. Rodar inteiro (execute_sql ou psql): termina em ROLLBACK, não deixa dados.
-- Sucesso = última linha 'OK 0012 ...'. Qualquer 'FALHOU: ...' indica o caso quebrado.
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

-- ===== 0012 CALENDÁRIO =====
-- A3 membro comum não cria evento
select pg_temp.como('aaaaaaaa-0000-0000-0000-000000000003');
select pg_temp.espera_erro($$select public.criar_evento_cla('Treino', now() + interval '1 day')$$, 'sem permissão');
-- A5 Vice cria
select pg_temp.como('aaaaaaaa-0000-0000-0000-000000000005');
insert into t_ids select 'ev1', public.criar_evento_cla('Raid de sábado', now() + interval '2 days', now() + interval '2 days 2 hours', 'Leva C4', 'Servidor 3', 'raid');
insert into t_ids select 'ev_old', public.criar_evento_cla('Passado', now() - interval '3 days');
select pg_temp.espera_erro($$select public.criar_evento_cla('Ruim', now(), now() - interval '1 hour')$$, 'check');
-- membros respondem
select pg_temp.como('aaaaaaaa-0000-0000-0000-000000000003');
select public.confirmar_presenca((select v from t_ids where k='ev1'), 'vou');
select public.confirmar_presenca((select v from t_ids where k='ev1'), 'talvez');   -- troca a resposta
select pg_temp.espera_erro(format('select public.confirmar_presenca(%L,%L)', (select v from t_ids where k='ev1'), 'sim'), 'inválida');
select pg_temp.espera_erro(format('select public.confirmar_presenca(%L,%L)', (select v from t_ids where k='ev_old'), 'vou'), 'já passou');
select pg_temp.checa((select talvez from public.calendario_resumo where id = (select v from t_ids where k='ev1')) = 1, 'resumo conta talvez');
select pg_temp.checa((select minha_resposta from public.calendario_resumo where id = (select v from t_ids where k='ev1')) = 'talvez', 'minha resposta');
select pg_temp.como('aaaaaaaa-0000-0000-0000-000000000002');
select public.confirmar_presenca((select v from t_ids where k='ev1'), 'vou');
select pg_temp.checa((select count(*) from public.calendario_presencas) = 2, 'duas respostas');
-- seguidor não vê nem confirma
select pg_temp.como('aaaaaaaa-0000-0000-0000-000000000004');
select pg_temp.checa((select count(*) from public.calendario_eventos) = 0, 'seguidor não vê eventos');
select pg_temp.espera_erro(format('select public.confirmar_presenca(%L,%L)', (select v from t_ids where k='ev1'), 'vou'), 'sem acesso');
-- B isolado
select pg_temp.como('bbbbbbbb-0000-0000-0000-000000000001');
select pg_temp.checa((select count(*) from public.calendario_eventos) + (select count(*) from public.calendario_resumo) = 0, 'B não vê eventos de A');
select pg_temp.espera_erro(format('select public.confirmar_presenca(%L,%L)', (select v from t_ids where k='ev1'), 'vou'), 'não encontrado');
select pg_temp.espera_erro(format('select public.cancelar_evento_cla(%L,%L)', (select v from t_ids where k='ev1'), 'x'), 'não encontrado');
-- editar e cancelar
select pg_temp.como('aaaaaaaa-0000-0000-0000-000000000001');
select public.editar_evento_cla((select v from t_ids where k='ev1'), p_local => 'Servidor 4');
select pg_temp.checa((select local from public.calendario_eventos where id = (select v from t_ids where k='ev1')) = 'Servidor 4', 'editou local');
select pg_temp.espera_erro(format('select public.cancelar_evento_cla(%L,%L)', (select v from t_ids where k='ev1'), ''), 'motivo');
select public.cancelar_evento_cla((select v from t_ids where k='ev1'), 'chuva de hacker');
select pg_temp.espera_erro(format('select public.confirmar_presenca(%L,%L)', (select v from t_ids where k='ev1'), 'vou'), 'cancelado');
select pg_temp.checa((select count(*) from public.calendario_eventos) = 2, 'cancelado continua no histórico');
-- nada apagável
select pg_temp.espera_erro($$delete from public.calendario_eventos$$, 'permission denied');
select pg_temp.espera_erro($$delete from public.calendario_presencas$$, 'permission denied');
select pg_temp.espera_erro($$update public.calendario_presencas set resposta='vou'$$, 'permission denied');
-- módulo desligado
reset role;
update public.clas set config = jsonb_set(config, '{modulos,calendario}', 'false') where id = (select a from t_cla);
set local role authenticated;
select pg_temp.espera_erro($$select public.criar_evento_cla('X', now() + interval '1 day')$$, 'desligado');
select pg_temp.checa((select count(*) from public.calendario_eventos) = 0, 'desligado esconde eventos');
reset role;
update public.clas set config = jsonb_set(config, '{modulos,calendario}', 'true') where id = (select a from t_cla);
set local role authenticated;
select 'OK 0012 calendario' as resultado;
rollback;
