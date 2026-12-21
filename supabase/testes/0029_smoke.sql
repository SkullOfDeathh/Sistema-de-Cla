-- Smoke test 0029 — Pendências dos módulos (fila do líder). Rodar inteiro (execute_sql ou psql): termina em ROLLBACK, não deixa dados.
-- Sucesso = última linha 'OK 0029 ...'. Qualquer 'FALHOU: ...' indica o caso quebrado.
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

-- ===== 0029 PENDÊNCIAS DOS MÓDULOS =====
-- A3 lança depósito e contribuição; A5 lança loot; anon candidata
select pg_temp.como('aaaaaaaa-0000-0000-0000-000000000003');
insert into t_ids select 'dep', public.registrar_movimento_cofre('deposito','Pedra',10);
insert into t_ids select 'craft', public.pedir_craft('AK',1);
select pg_temp.como('aaaaaaaa-0000-0000-0000-000000000002');
insert into t_ids select 'meta', public.definir_meta_upkeep('Pedra', 100, 'dia');
select pg_temp.como('aaaaaaaa-0000-0000-0000-000000000003');
insert into t_ids select 'contrib', public.contribuir_upkeep((select v from t_ids where k='meta'), 10);
select pg_temp.como('aaaaaaaa-0000-0000-0000-000000000005');
insert into t_ids select 'raid', public.registrar_loot(current_date,'Base Y',array['aaaaaaaa-1111-0000-0000-000000000003']::uuid[],'[{"item":"C4","qtd":1}]');
set local role anon;
select set_config('request.jwt.claims', '{"role":"anon"}', true);
select public.candidatar('teste-smoke-a','Novato','55550001','oi',null);
set local role authenticated;
-- líder supremo vê tudo
select pg_temp.como('aaaaaaaa-0000-0000-0000-000000000001');
select pg_temp.checa((select array_agg(area order by area) from public.pendencias_modulos())
  = array['candidatura','cofre_movimento','loot','pedido_craft','upkeep'], 'líder vê as 5 áreas');
-- Vice não vê o próprio loot (não pode decidir), vê o resto
select pg_temp.como('aaaaaaaa-0000-0000-0000-000000000005');
select pg_temp.checa(not exists (select 1 from public.pendencias_modulos() where area = 'loot'), 'vice não vê o próprio loot');
select pg_temp.checa(exists (select 1 from public.pendencias_modulos() where area = 'cofre_movimento'), 'vice vê cofre');
-- Tesoureiro: cofre, craft e upkeep; sem loot (sem loot_aprovar) e sem candidatura
select pg_temp.como('aaaaaaaa-0000-0000-0000-000000000002');
select pg_temp.checa((select array_agg(area order by area) from public.pendencias_modulos())
  = array['cofre_movimento','pedido_craft','upkeep'], 'tesoureiro vê cofre/craft/upkeep');
-- autor (A3, sem permissões de decisão) não vê nada
select pg_temp.como('aaaaaaaa-0000-0000-0000-000000000003');
select pg_temp.checa((select count(*) from public.pendencias_modulos()) = 0, 'membro comum sem pendências');
-- seguidor e B
select pg_temp.como('aaaaaaaa-0000-0000-0000-000000000004');
select pg_temp.checa((select count(*) from public.pendencias_modulos()) = 0, 'seguidor sem pendências');
select pg_temp.como('bbbbbbbb-0000-0000-0000-000000000001');
select pg_temp.checa((select count(*) from public.pendencias_modulos()) = 0, 'B não vê pendências de A');
-- módulo desligado some da fila
reset role;
update public.clas set config = jsonb_set(config, '{modulos,cofre}', 'false') where id = (select a from t_cla);
set local role authenticated;
select pg_temp.como('aaaaaaaa-0000-0000-0000-000000000001');
select pg_temp.checa(not exists (select 1 from public.pendencias_modulos() where area in ('cofre_movimento','pedido_craft')), 'cofre desligado some da fila');
-- anon não chama
set local role anon;
select pg_temp.espera_erro($$select * from public.pendencias_modulos()$$, 'permission denied');
set local role authenticated;
select 'OK 0029 pendencias' as resultado;
rollback;
