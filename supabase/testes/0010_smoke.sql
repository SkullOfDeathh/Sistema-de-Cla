-- Smoke test 0010 — Cofre. Rodar inteiro (execute_sql ou psql): termina em ROLLBACK, não deixa dados.
-- Sucesso = última linha 'OK 0010 ...'. Qualquer 'FALHOU: ...' indica o caso quebrado.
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

-- ===== 0010 COFRE =====
-- A3 (Membro: cofre_registrar, sem cofre_ver) deposita 100 Pedra
select pg_temp.como('aaaaaaaa-0000-0000-0000-000000000003');
insert into t_ids select 'dep1', public.registrar_movimento_cofre('deposito','Pedra',100,null,'p/1.png','hashX');
-- membro comum não vê saldo
select pg_temp.espera_erro($$select * from public.cofre_saldo()$$, 'sem permissão');
-- mas vê o próprio movimento
select pg_temp.checa((select count(*) from public.cofre_movimentos) = 1, 'A3 vê só o próprio movimento');
-- não pode aprovar
select pg_temp.espera_erro(format('select public.decidir_movimento_cofre(%L,true)', (select v from t_ids where k='dep1')), 'sem permissão');
-- seguidor (A4) não lança nada
select pg_temp.como('aaaaaaaa-0000-0000-0000-000000000004');
select pg_temp.espera_erro($$select public.registrar_movimento_cofre('deposito','Pedra',1)$$, 'sem acesso');
select pg_temp.checa((select count(*) from public.cofre_movimentos) = 0, 'seguidor não vê cofre');
-- Recruta (A6, sem cofre_registrar) não lança
select pg_temp.como('aaaaaaaa-0000-0000-0000-000000000006');
select pg_temp.espera_erro($$select public.registrar_movimento_cofre('deposito','Pedra',1)$$, 'sem permissão');

-- A2 Tesoureiro aprova depósito de A3
select pg_temp.como('aaaaaaaa-0000-0000-0000-000000000002');
select public.decidir_movimento_cofre((select v from t_ids where k='dep1'), true, 'ok');
select pg_temp.checa((select saldo from public.cofre_saldo() where item = 'Pedra') = 100, 'saldo 100 após aprovação');
-- A2 pede retirada de 30 sem motivo → erro; com motivo ok
select pg_temp.espera_erro($$select public.registrar_movimento_cofre('retirada','pedra',30)$$, 'motivo');
insert into t_ids select 'ret1', public.registrar_movimento_cofre('retirada',' pedra ',30,'base nova');
-- pendente não conta no saldo
select pg_temp.checa((select saldo from public.cofre_saldo() where item ilike 'pedra') = 100, 'pendente não conta');
-- quem pede não aprova o próprio
select pg_temp.espera_erro(format('select public.decidir_movimento_cofre(%L,true)', (select v from t_ids where k='ret1')), 'próprio');
-- print repetido sinalizado
insert into t_ids select 'dep2', public.registrar_movimento_cofre('deposito','Metal',5,null,'p/2.png','hashX');
select pg_temp.checa((select print_repetido from public.cofre_movimentos where id = (select v from t_ids where k='dep2')), 'print repetido marcado');

-- A5 Vice aprova retirada; saldo 70
select pg_temp.como('aaaaaaaa-0000-0000-0000-000000000005');
select public.decidir_movimento_cofre((select v from t_ids where k='ret1'), true);
select pg_temp.checa((select saldo from public.cofre_saldo() where item ilike 'pedra') = 70, 'saldo 70 após retirada');
-- retirada maior que o saldo não é aprovada
insert into t_ids select 'ret2', public.registrar_movimento_cofre('retirada','Pedra',500,'teste');
select pg_temp.como('aaaaaaaa-0000-0000-0000-000000000002');
select pg_temp.espera_erro(format('select public.decidir_movimento_cofre(%L,true)', (select v from t_ids where k='ret2')), 'saldo insuficiente');
select public.decidir_movimento_cofre((select v from t_ids where k='ret2'), false, 'sem saldo');
-- decidir de novo: não está pendente
select pg_temp.espera_erro(format('select public.decidir_movimento_cofre(%L,true)', (select v from t_ids where k='ret2')), 'não está pendente');

-- correção: anula o depósito de 100 e lança 90 (pendente)
insert into t_ids select 'cor1', public.corrigir_movimento_cofre((select v from t_ids where k='dep1'), null, 90, 'contei errado');
select pg_temp.checa((select status from public.cofre_movimentos where id = (select v from t_ids where k='dep1')) = 'anulado', 'antigo anulado');
select pg_temp.checa((select saldo from public.cofre_saldo() where item ilike 'pedra') = -30, 'saldo sem o anulado');
select pg_temp.como('aaaaaaaa-0000-0000-0000-000000000005');
select public.decidir_movimento_cofre((select v from t_ids where k='cor1'), true);
select pg_temp.checa((select saldo from public.cofre_saldo() where item ilike 'pedra') = 60, 'saldo 60 após correção');

-- conferência: contou 55 pedra e 3 madeira; metal pendente não conta
select pg_temp.como('aaaaaaaa-0000-0000-0000-000000000002');
insert into t_ids select 'conf1', public.registrar_conferencia('[{"item":"Pedra","qtd":55},{"item":"Madeira","qtd":3}]'::jsonb, 'p/c.png', 'hashC', 'semanal');
select pg_temp.checa((select divergencia from public.cofre_conferencia_itens where conferencia_id = (select v from t_ids where k='conf1') and item_chave='pedra') = -5, 'divergência pedra -5');
select pg_temp.checa((select divergencia from public.cofre_conferencia_itens where conferencia_id = (select v from t_ids where k='conf1') and item_chave='madeira') = 3, 'divergência madeira +3');
select pg_temp.checa((select total_divergencias from public.cofre_conferencias where id = (select v from t_ids where k='conf1')) = 2, 'total 2 divergências');
select pg_temp.espera_erro($$select public.registrar_conferencia('[]'::jsonb)$$, 'informe');
-- A3 (sem cofre_conferir) não confere
select pg_temp.como('aaaaaaaa-0000-0000-0000-000000000003');
select pg_temp.espera_erro($$select public.registrar_conferencia('[{"item":"Pedra","qtd":1}]'::jsonb)$$, 'sem permissão');

-- craft: A3 pede, A3 não aceita o próprio, A2 aceita → pronto → entregue
insert into t_ids select 'craft1', public.pedir_craft('AK', 2, 'raid sábado');
select pg_temp.espera_erro(format('select public.atualizar_craft(%L,%L)', (select v from t_ids where k='craft1'), 'aceito'), 'sem permissão');
select pg_temp.como('aaaaaaaa-0000-0000-0000-000000000002');
select public.atualizar_craft((select v from t_ids where k='craft1'), 'aceito');
select pg_temp.espera_erro(format('select public.atualizar_craft(%L,%L)', (select v from t_ids where k='craft1'), 'aberto'), 'não permitida');
select public.atualizar_craft((select v from t_ids where k='craft1'), 'pronto');
select public.atualizar_craft((select v from t_ids where k='craft1'), 'entregue');

-- isolamento: líder B não vê nada do cofre A, nem decide movimento de A
select pg_temp.como('bbbbbbbb-0000-0000-0000-000000000001');
select pg_temp.checa((select count(*) from public.cofre_movimentos) = 0, 'B não vê movimentos de A');
select pg_temp.checa((select count(*) from public.cofre_conferencias) = 0, 'B não vê conferências de A');
select pg_temp.checa((select count(*) from public.pedidos_craft) = 0, 'B não vê craft de A');
select pg_temp.checa(not exists (select 1 from public.cofre_saldo()), 'saldo de B vazio');
select pg_temp.espera_erro(format('select public.decidir_movimento_cofre(%L,true)', (select v from t_ids where k='dep2')), 'não encontrado');

-- nada apagável / nada editável direto
select pg_temp.como('aaaaaaaa-0000-0000-0000-000000000001');
select pg_temp.espera_erro($$delete from public.cofre_movimentos$$, 'permission denied');
select pg_temp.espera_erro($$update public.cofre_movimentos set qtd = 1$$, 'permission denied');
select pg_temp.espera_erro($$insert into public.cofre_movimentos(cla_id,tipo,item,qtd,membro_id) values ((select a from t_cla),'deposito','x',1,'aaaaaaaa-1111-0000-0000-000000000001')$$, 'permission denied');
select pg_temp.espera_erro($$delete from public.cofre_conferencias$$, 'permission denied');
select pg_temp.espera_erro($$delete from public.pedidos_craft$$, 'permission denied');
-- função interna não executável
select pg_temp.espera_erro($$select public.exigir_modulo('cofre')$$, 'permission denied');

-- módulo desligado bloqueia RPC e leitura
reset role;
update public.clas set config = jsonb_set(config, '{modulos,cofre}', 'false') where id = (select a from t_cla);
set local role authenticated;
select pg_temp.como('aaaaaaaa-0000-0000-0000-000000000001');
select pg_temp.espera_erro($$select public.registrar_movimento_cofre('deposito','Pedra',1)$$, 'desligado');
select pg_temp.espera_erro($$select * from public.cofre_saldo()$$, 'desligado');
select pg_temp.checa((select count(*) from public.cofre_movimentos) = 0, 'módulo desligado esconde log');
reset role;
update public.clas set config = jsonb_set(config, '{modulos,cofre}', 'true') where id = (select a from t_cla);
set local role authenticated;

-- anon não executa nada do cofre
set local role anon;
select pg_temp.espera_erro($$select * from public.cofre_saldo()$$, 'permission denied');
select pg_temp.espera_erro($$select count(*) from public.cofre_movimentos$$, 'permission denied');
set local role authenticated;
select 'OK 0010 cofre' as resultado;
rollback;
