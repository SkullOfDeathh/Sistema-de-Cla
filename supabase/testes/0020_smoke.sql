-- Smoke test 0020 — Recrutamento. Rodar inteiro (execute_sql ou psql): termina em ROLLBACK, não deixa dados.
-- Sucesso = última linha 'OK 0020 ...'. Qualquer 'FALHOU: ...' indica o caso quebrado.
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

-- ===== 0020 RECRUTAMENTO =====
-- liderança cria vaga
select pg_temp.como('aaaaaaaa-0000-0000-0000-000000000003');
select pg_temp.espera_erro($$select public.criar_vaga('Farmer')$$, 'sem permissão');
select pg_temp.como('aaaaaaaa-0000-0000-0000-000000000005');
insert into t_ids select 'vg1', public.criar_vaga('Farmer noturno', 'Farm de pedra à noite', '16+ e ativo');
-- página pública: anon (sem login)
set local role anon;
select set_config('request.jwt.claims', '{"role":"anon"}', true);
select pg_temp.checa((select count(*) from public.vagas_abertas('teste-smoke-a')) = 1, 'anon vê vaga aberta');
select pg_temp.checa((select count(*) from public.vagas_abertas('teste-smoke-b')) = 0, 'clã B sem vagas');
select pg_temp.checa(public.candidatar('teste-smoke-a', 'Novato', '55550001', 'Quero entrar', 'discord novato', (select v from t_ids where k='vg1')), 'anon candidata');
select public.candidatar('teste-smoke-a', 'Novato', '55550001', 'de novo', null);
select public.candidatar('teste-smoke-a', 'Novato', '55550001', 'de novo 2', null);
select pg_temp.espera_erro($$select public.candidatar('teste-smoke-a','Novato','55550001','4a vez',null)$$, 'limite');
select pg_temp.espera_erro($$select public.candidatar('teste-smoke-a','Novato','abc','x',null)$$, 'ID no Oxide inválido');
select pg_temp.espera_erro($$select public.candidatar('teste-smoke-a','N','55550002','x',null)$$, 'nick');
select pg_temp.espera_erro($$select public.candidatar('teste-smoke-a','Novato2','55550002',repeat('a',501),null)$$, 'muito longa');
select pg_temp.espera_erro($$select public.candidatar('nao-existe','Novato2','55550002','x',null)$$, 'indisponível');
-- anon não lê tabelas nem chama outras RPCs
select pg_temp.espera_erro($$select count(*) from public.candidaturas$$, 'permission denied');
select pg_temp.espera_erro($$select count(*) from public.vagas$$, 'permission denied');
select pg_temp.espera_erro($$select public.criar_vaga('x')$$, 'permission denied');
select pg_temp.espera_erro($$select public.decidir_candidatura(gen_random_uuid(),'aceita')$$, 'permission denied');
set local role authenticated;
-- membro comum vê vagas mas não candidaturas
select pg_temp.como('aaaaaaaa-0000-0000-0000-000000000003');
select pg_temp.checa((select count(*) from public.vagas) = 1, 'membro vê vagas');
select pg_temp.checa((select count(*) from public.candidaturas) = 0, 'membro comum não vê candidaturas');
-- seguidor logado também pode candidatar (é público), mas não vê nada
select pg_temp.como('aaaaaaaa-0000-0000-0000-000000000004');
select public.candidatar('teste-smoke-a', 'Seguidor', '55550003', 'oi', null);
select pg_temp.checa((select count(*) from public.vagas) + (select count(*) from public.candidaturas) = 0, 'seguidor não vê');
-- liderança decide
select pg_temp.como('aaaaaaaa-0000-0000-0000-000000000005');
select pg_temp.checa((select count(*) from public.candidaturas) = 4, 'liderança vê 4 candidaturas');
insert into t_ids select 'cd1', id from public.candidaturas where vaga_id is not null;
select public.decidir_candidatura((select v from t_ids where k='cd1'), 'em_analise');
select public.decidir_candidatura((select v from t_ids where k='cd1'), 'aceita', 'chamar no jogo');
select pg_temp.espera_erro(format('select public.decidir_candidatura(%L,%L)', (select v from t_ids where k='cd1'), 'recusada'), 'já decidida');
select pg_temp.espera_erro(format('select public.decidir_candidatura(%L,%L)', (select v from t_ids where k='cd1'), 'nova'), 'inválido');
-- B isolado
select pg_temp.como('bbbbbbbb-0000-0000-0000-000000000001');
select pg_temp.checa((select count(*) from public.candidaturas) + (select count(*) from public.vagas) = 0, 'B isolado');
select pg_temp.espera_erro(format('select public.fechar_vaga(%L)', (select v from t_ids where k='vg1')), 'não encontrada');
-- fechar vaga some da página pública; candidatar para vaga fechada falha
select pg_temp.como('aaaaaaaa-0000-0000-0000-000000000001');
select public.fechar_vaga((select v from t_ids where k='vg1'), 'preenchida');
select pg_temp.checa((select count(*) from public.vagas_abertas('teste-smoke-a')) = 0, 'vaga fechada some');
select pg_temp.espera_erro(format('select public.candidatar(%L,%L,%L,%L,%L,%L)', 'teste-smoke-a','Outro','55550009','x',null,(select v from t_ids where k='vg1')), 'vaga fechada');
-- nada apagável
select pg_temp.espera_erro($$delete from public.candidaturas$$, 'permission denied');
select pg_temp.espera_erro($$delete from public.vagas$$, 'permission denied');
select pg_temp.espera_erro($$update public.candidaturas set status = 'aceita'$$, 'permission denied');
-- módulo desligado: página pública vazia e candidatura bloqueada
reset role;
update public.clas set config = jsonb_set(config, '{modulos,recrutamento}', 'false') where id = (select a from t_cla);
set local role anon;
select set_config('request.jwt.claims', '{"role":"anon"}', true);
select pg_temp.espera_erro($$select public.candidatar('teste-smoke-a','Outro','55550010','x',null)$$, 'indisponível');
set local role authenticated;
select pg_temp.como('aaaaaaaa-0000-0000-0000-000000000001');
select pg_temp.espera_erro($$select public.criar_vaga('x')$$, 'desligado');
select pg_temp.checa((select count(*) from public.candidaturas) = 0, 'desligado esconde');
reset role;
update public.clas set config = jsonb_set(config, '{modulos,recrutamento}', 'true') where id = (select a from t_cla);
set local role authenticated;
select 'OK 0020 recrutamento' as resultado;
rollback;
