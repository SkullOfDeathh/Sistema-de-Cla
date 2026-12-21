-- Smoke test 0018 — Sucessão. Rodar inteiro (execute_sql ou psql): termina em ROLLBACK, não deixa dados.
-- Sucesso = última linha 'OK 0018 ...'. Qualquer 'FALHOU: ...' indica o caso quebrado.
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

-- ===== 0018 SUCESSÃO =====
-- Vice (tem sucessao_gerenciar) NÃO define segundo: só o líder supremo
select pg_temp.como('aaaaaaaa-0000-0000-0000-000000000005');
select pg_temp.espera_erro($$select public.definir_segundo_comando('aaaaaaaa-1111-0000-0000-000000000005')$$, 'só o líder supremo');
-- A1 supremo define A5, depois troca para A2
select pg_temp.como('aaaaaaaa-0000-0000-0000-000000000001');
insert into t_ids select 's1', public.definir_segundo_comando('aaaaaaaa-1111-0000-0000-000000000005', 'vice de confiança');
select pg_temp.espera_erro($$select public.definir_segundo_comando('aaaaaaaa-1111-0000-0000-000000000001')$$, 'escolha um membro');
select pg_temp.espera_erro($$select public.definir_segundo_comando('bbbbbbbb-1111-0000-0000-000000000001')$$, 'escolha um membro');
insert into t_ids select 's2', public.definir_segundo_comando('aaaaaaaa-1111-0000-0000-000000000002');
select pg_temp.checa((select count(*) from public.sucessao) = 2 and (select count(*) from public.sucessao where ativo) = 1, 'histórico mantém o anterior');
select pg_temp.checa((select membro_id from public.sucessao where ativo) = 'aaaaaaaa-1111-0000-0000-000000000002', 'A2 é o segundo');
-- decisões: Vice registra; membro comum não registra nem vê
select pg_temp.como('aaaaaaaa-0000-0000-0000-000000000005');
insert into t_ids select 'd1', public.registrar_decisao('Meta sobe', 'A partir de segunda a meta de pedra sobe para 6k.');
insert into t_ids select 'd2', public.registrar_decisao('Meta sobe', 'Correção: sobe para 5,5k.', (select v from t_ids where k='d1'));
select pg_temp.checa((select status from public.decisoes_lideranca where id = (select v from t_ids where k='d1')) = 'anulada', 'decisão corrigida anulada');
select pg_temp.como('aaaaaaaa-0000-0000-0000-000000000003');
select pg_temp.espera_erro($$select public.registrar_decisao('x','y')$$, 'sem permissão');
select pg_temp.checa((select count(*) from public.decisoes_lideranca) = 0, 'membro comum não vê decisões');
select pg_temp.checa((select count(*) from public.sucessao where ativo) = 1, 'membro vê quem é o segundo');
-- seguidor e B
select pg_temp.como('aaaaaaaa-0000-0000-0000-000000000004');
select pg_temp.checa((select count(*) from public.sucessao) = 0, 'seguidor não vê');
select pg_temp.como('bbbbbbbb-0000-0000-0000-000000000001');
select pg_temp.checa((select count(*) from public.sucessao) + (select count(*) from public.decisoes_lideranca) = 0, 'B isolado');
select pg_temp.espera_erro(format('select public.anular_decisao(%L,%L)', (select v from t_ids where k='d2'), 'x'), 'não encontrada');
select pg_temp.espera_erro($$select public.definir_segundo_comando('aaaaaaaa-1111-0000-0000-000000000003')$$, 'escolha um membro');
-- remover segundo (null)
select pg_temp.como('aaaaaaaa-0000-0000-0000-000000000001');
select public.definir_segundo_comando(null, 'sem segundo por ora');
select pg_temp.checa((select count(*) from public.sucessao where ativo) = 0, 'sem segundo ativo');
-- nada apagável
select pg_temp.espera_erro($$delete from public.sucessao$$, 'permission denied');
select pg_temp.espera_erro($$delete from public.decisoes_lideranca$$, 'permission denied');
-- módulo desligado
reset role;
update public.clas set config = jsonb_set(config, '{modulos,sucessao}', 'false') where id = (select a from t_cla);
set local role authenticated;
select pg_temp.espera_erro($$select public.definir_segundo_comando('aaaaaaaa-1111-0000-0000-000000000002')$$, 'desligado');
select pg_temp.checa((select count(*) from public.sucessao) = 0, 'desligado esconde');
reset role;
update public.clas set config = jsonb_set(config, '{modulos,sucessao}', 'true') where id = (select a from t_cla);
set local role authenticated;
select 'OK 0018 sucessao' as resultado;
rollback;
