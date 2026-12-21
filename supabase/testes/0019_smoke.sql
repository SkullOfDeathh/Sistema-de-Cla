-- Smoke test 0019 — Alts. Rodar inteiro (execute_sql ou psql): termina em ROLLBACK, não deixa dados.
-- Sucesso = última linha 'OK 0019 ...'. Qualquer 'FALHOU: ...' indica o caso quebrado.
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

-- ===== 0019 ALTS =====
-- A3 sem membros_gerenciar
select pg_temp.como('aaaaaaaa-0000-0000-0000-000000000003');
select pg_temp.espera_erro($$select public.vincular_alt('aaaaaaaa-1111-0000-0000-000000000007','aaaaaaaa-1111-0000-0000-000000000003')$$, 'sem permissão');
-- A5 Vice vincula AltSemLogin (7) → Comum (3)
select pg_temp.como('aaaaaaaa-0000-0000-0000-000000000005');
select public.vincular_alt('aaaaaaaa-1111-0000-0000-000000000007', 'aaaaaaaa-1111-0000-0000-000000000003');
select pg_temp.checa((select alt_de from public.membros_publico where id = 'aaaaaaaa-1111-0000-0000-000000000007') = 'aaaaaaaa-1111-0000-0000-000000000003', 'alt vinculada');
-- alt não pode ser alt de si mesma
select pg_temp.espera_erro($$select public.vincular_alt('aaaaaaaa-1111-0000-0000-000000000006','aaaaaaaa-1111-0000-0000-000000000006')$$, 'si mesma');
-- principal que é alt não pode receber alt
select pg_temp.espera_erro($$select public.vincular_alt('aaaaaaaa-1111-0000-0000-000000000006','aaaaaaaa-1111-0000-0000-000000000007')$$, 'já é alt');
-- conta que tem alts não pode virar alt
select pg_temp.espera_erro($$select public.vincular_alt('aaaaaaaa-1111-0000-0000-000000000003','aaaaaaaa-1111-0000-0000-000000000002')$$, 'uma alt não pode ter alt');
-- conta já alt: desvincular antes
select pg_temp.espera_erro($$select public.vincular_alt('aaaaaaaa-1111-0000-0000-000000000007','aaaaaaaa-1111-0000-0000-000000000002')$$, 'desvincule');
-- líder supremo não vira alt
select pg_temp.espera_erro($$select public.vincular_alt('aaaaaaaa-1111-0000-0000-000000000001','aaaaaaaa-1111-0000-0000-000000000002')$$, 'líder supremo');
-- principal de outro clã
select pg_temp.espera_erro($$select public.vincular_alt('aaaaaaaa-1111-0000-0000-000000000006','bbbbbbbb-1111-0000-0000-000000000001')$$, 'não é membro');
-- trigger vale também pelo editar_ficha (0001): alt de si via p_alt_de
select pg_temp.espera_erro($$select public.editar_ficha('aaaaaaaa-1111-0000-0000-000000000006', p_alt_de => 'aaaaaaaa-1111-0000-0000-000000000007')$$, 'já é alt');
-- B não mexe em A
select pg_temp.como('bbbbbbbb-0000-0000-0000-000000000001');
select pg_temp.espera_erro($$select public.vincular_alt('aaaaaaaa-1111-0000-0000-000000000006','aaaaaaaa-1111-0000-0000-000000000002')$$, 'não encontrada');
select pg_temp.espera_erro($$select public.desvincular_alt('aaaaaaaa-1111-0000-0000-000000000007','x')$$, 'não é alt');
-- seguidor
select pg_temp.como('aaaaaaaa-0000-0000-0000-000000000004');
select pg_temp.espera_erro($$select public.desvincular_alt('aaaaaaaa-1111-0000-0000-000000000007','x')$$, 'sem acesso');
-- desvincular com log
select pg_temp.como('aaaaaaaa-0000-0000-0000-000000000005');
select pg_temp.espera_erro($$select public.desvincular_alt('aaaaaaaa-1111-0000-0000-000000000007','')$$, 'motivo');
select public.desvincular_alt('aaaaaaaa-1111-0000-0000-000000000007', 'era outra pessoa');
select pg_temp.checa((select count(*) from public.eventos where acao in ('vincular_alt','desvincular_alt')) = 2, 'log de vincular/desvincular');
-- trigger interna não executável; membros sem escrita direta
select pg_temp.espera_erro($$update public.membros set alt_de = null$$, 'permission denied');
select pg_temp.espera_erro($$delete from public.membros$$, 'permission denied');
-- módulo desligado
reset role;
update public.clas set config = jsonb_set(config, '{modulos,alts}', 'false') where id = (select a from t_cla);
set local role authenticated;
select pg_temp.espera_erro($$select public.vincular_alt('aaaaaaaa-1111-0000-0000-000000000007','aaaaaaaa-1111-0000-0000-000000000003')$$, 'desligado');
reset role;
update public.clas set config = jsonb_set(config, '{modulos,alts}', 'true') where id = (select a from t_cla);
set local role authenticated;
select 'OK 0019 alts' as resultado;
rollback;
