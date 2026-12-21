-- Smoke test 0006 — rodar inteiro (psql ou execute_sql): termina em ROLLBACK, não deixa dados.
-- Sucesso = última linha 'OK 0006'. Qualquer 'FALHOU: ...' (RAISE EXCEPTION) indica o caso quebrado.
begin;
-- ---------- FIXTURE NÚCLEO (0001–0009) ----------
-- Clã A: A1 líder supremo · A2 Oficial · A3 Membro · A4 seguidor · A5 Vice-líder · A6 Recruta · A7 seguidor
-- Clã B: B1 líder supremo · B2 Membro.  Fichas: aaaaaaaa-1111-...-00N / bbbbbbbb-1111-...-00N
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
-- FKs sem índice (nas tabelas pedidas) — vazio = ok
create function pg_temp.fk_sem_indice(p_tabelas text[]) returns text language sql as $f$
  select string_agg(c.conrelid::regclass || '.' || c.conname, ', ') from pg_constraint c
   where c.contype = 'f' and c.connamespace = 'public'::regnamespace
     and c.conrelid::regclass::text = any (select 'public.' || t from unnest(p_tabelas) t union select t from unnest(p_tabelas) t)
     and not exists (select 1 from pg_index i where i.indrelid = c.conrelid
                       and (i.indkey::int2[])[0:array_length(c.conkey,1)-1] @> c.conkey
                       and (i.indkey::int2[])[0:array_length(c.conkey,1)-1] <@ c.conkey)
$f$;
grant execute on all functions in schema pg_temp to authenticated, anon;

insert into auth.users(id, email) select u::uuid, u || '@t.dev' from unnest(array[
 'aaaaaaaa-0000-0000-0000-000000000001','aaaaaaaa-0000-0000-0000-000000000002','aaaaaaaa-0000-0000-0000-000000000003',
 'aaaaaaaa-0000-0000-0000-000000000004','aaaaaaaa-0000-0000-0000-000000000005','aaaaaaaa-0000-0000-0000-000000000006',
 'aaaaaaaa-0000-0000-0000-000000000007','bbbbbbbb-0000-0000-0000-000000000001','bbbbbbbb-0000-0000-0000-000000000002']) u;

create temp table t_cla as
  select public.criar_cla('teste-nucleo-a','Clã A','TA',null) as a, public.criar_cla('teste-nucleo-b','Clã B','TB',null) as b;
grant select on t_cla to authenticated, anon;
create temp table t_ids(k text primary key, v uuid);
grant select, insert, update on t_ids to authenticated, anon;

insert into public.perfis(user_id, cla_id, display_name, papel)
select u.id, case when u.id::text like 'aaaa%' then (select a from t_cla) else (select b from t_cla) end, 'x',
       case when u.id::text in ('aaaaaaaa-0000-0000-0000-000000000004','aaaaaaaa-0000-0000-0000-000000000007') then 'seguidor' else 'membro' end
  from auth.users u where u.email like '%@t.dev';

insert into public.membros(id, cla_id, user_id, id_oxide, nick, patente_id, status, grupo, lider_supremo, entrou_em)
select m.id::uuid, c.cla, m.u::uuid, m.ox, m.nick,
       (select id from public.patentes p where p.cla_id = c.cla and p.nome = m.pat), 'ativo', m.grupo, m.sup, current_date - 30
  from (values
    ('aaaaaaaa-1111-0000-0000-000000000001','aaaaaaaa-0000-0000-0000-000000000001','10000001','LiderA','Líder',true,'elite','a'),
    ('aaaaaaaa-1111-0000-0000-000000000002','aaaaaaaa-0000-0000-0000-000000000002','10000002','Oficial','Oficial',false,'elite','a'),
    ('aaaaaaaa-1111-0000-0000-000000000003','aaaaaaaa-0000-0000-0000-000000000003','10000003','Comum','Membro',false,'casual','a'),
    ('aaaaaaaa-1111-0000-0000-000000000005','aaaaaaaa-0000-0000-0000-000000000005','10000005','Vice','Vice-líder',false,'elite','a'),
    ('aaaaaaaa-1111-0000-0000-000000000006','aaaaaaaa-0000-0000-0000-000000000006','10000006','Recruta','Recruta',false,'casual','a'),
    ('bbbbbbbb-1111-0000-0000-000000000001','bbbbbbbb-0000-0000-0000-000000000001','20000001','LiderB','Líder',true,'elite','b'),
    ('bbbbbbbb-1111-0000-0000-000000000002','bbbbbbbb-0000-0000-0000-000000000002','20000002','ComumB','Membro',false,'casual','b')
  ) m(id,u,ox,nick,pat,sup,grupo,cl)
  cross join lateral (select case m.cl when 'a' then (select a from t_cla) else (select b from t_cla) end as cla) c;

set local role authenticated;
-- ---------- FIM DO FIXTURE ----------

-- ===== 0006 MEDALHAS E DESTAQUES =====
reset role;
select public.semear_recursos_padrao((select a from t_cla));
insert into t_ids select 'madeira', id from public.recursos where cla_id = (select a from t_cla) and chave = 'madeira';
insert into t_ids select 'sulfur', id from public.recursos where cla_id = (select a from t_cla) and chave = 'sulfur';
create temp table t_d as select public.inicio_semana(public.hoje_br()) + 7 as ws;  -- semana que vem (isolada)
grant select on t_d to authenticated;
create function pg_temp.ent(p_membro text, p_data date, p_qtd int, p_status text, p_rec text default 'madeira') returns void language sql as $f$
  insert into public.entregas(cla_id, membro_id, data, itens, status)
  values ((select a from t_cla), p_membro::uuid, p_data,
          jsonb_build_array(jsonb_build_object('recurso_id', (select v from t_ids where k = p_rec), 'qtd', p_qtd)), p_status)
$f$;
select pg_temp.ent('aaaaaaaa-1111-0000-0000-000000000003', (select ws from t_d), 300, 'aprovado');
select pg_temp.ent('aaaaaaaa-1111-0000-0000-000000000006', (select ws from t_d) + 1, 200, 'aprovado');
select pg_temp.ent('aaaaaaaa-1111-0000-0000-000000000006', (select ws from t_d) + 1, 150, 'aprovado', 'sulfur');
select pg_temp.ent('aaaaaaaa-1111-0000-0000-000000000002', (select ws from t_d) + 1, 5000, 'pendente', 'sulfur');
insert into public.metas(cla_id, periodo, recurso_id, quantidade, grupo, vigente_desde)
values ((select a from t_cla), 'semanal', (select v from t_ids where k='madeira'), 250, 'todos', public.hoje_br());
set local role authenticated;

select pg_temp.como('aaaaaaaa-0000-0000-0000-000000000003');
create temp table t_dst as select * from public.destaques('semana', (select ws from t_d));
select pg_temp.checa((select nick from t_dst where categoria = 'top_total') = 'Recruta', 'top total = Recruta (350)');
select pg_temp.checa((select nick from t_dst where categoria = 'top_recurso' and recurso = 'Madeira') = 'Comum', 'top madeira = Comum');
select pg_temp.checa((select nick from t_dst where categoria = 'top_recurso' and recurso = 'Sulfur') = 'Recruta', 'top sulfur = Recruta (pendente não conta)');
select pg_temp.checa((select array_agg(nick order by nick) from t_dst where categoria = 'meta_batida') = array['Comum'], 'só Comum bateu a meta de madeira');
select pg_temp.como('aaaaaaaa-0000-0000-0000-000000000004');
select pg_temp.espera_erro($$select * from public.destaques('semana', null)$$, 'só membros');

-- conceder: só farm_metas; membro do mesmo clã; nada de autoconcessão (salvo supremo)
select pg_temp.como('aaaaaaaa-0000-0000-0000-000000000003');
select pg_temp.espera_erro($$select public.conceder_medalha('aaaaaaaa-1111-0000-0000-000000000003','Eu mesmo')$$, 'sem permissão');
select pg_temp.como('aaaaaaaa-0000-0000-0000-000000000005');
select pg_temp.espera_erro($$select public.conceder_medalha('aaaaaaaa-1111-0000-0000-000000000005','Eu mesmo')$$, 'própria');
select pg_temp.espera_erro($$select public.conceder_medalha('bbbbbbbb-1111-0000-0000-000000000001','Outro clã')$$, 'membro não encontrado');
select pg_temp.espera_erro($$select public.conceder_medalha('aaaaaaaa-1111-0000-0000-000000000003','')$$, 'título');
insert into t_ids select 'med1', public.conceder_medalha('aaaaaaaa-1111-0000-0000-000000000003', 'Rei da madeira', 'top da semana', 'destaque_semana', (select ws from t_d));
select pg_temp.espera_erro(format($$select public.conceder_medalha('aaaaaaaa-1111-0000-0000-000000000003','Rei da madeira',null,'destaque_semana',%L)$$, (select ws from t_d)), 'já tem');
select pg_temp.espera_erro($$select public.conceder_medalha('aaaaaaaa-1111-0000-0000-000000000003','X',null,'inventada')$$, 'tipo');
-- todos do clã veem; B e seguidor não
select pg_temp.como('aaaaaaaa-0000-0000-0000-000000000006');
select pg_temp.checa((select count(*) from public.medalhas where status = 'ativa') = 1, 'membro vê medalhas do clã');
select pg_temp.como('aaaaaaaa-0000-0000-0000-000000000004');
select pg_temp.checa((select count(*) from public.medalhas) = 0, 'seguidor não vê medalhas');
select pg_temp.como('bbbbbbbb-0000-0000-0000-000000000001');
select pg_temp.checa((select count(*) from public.medalhas) = 0, 'B não vê medalhas de A');
select pg_temp.espera_erro(format($$select public.anular_medalha(%L,'x')$$, (select v from t_ids where k='med1')), 'não encontrada');
-- anular (com motivo) e reconceder
select pg_temp.como('aaaaaaaa-0000-0000-0000-000000000005');
select pg_temp.espera_erro(format($$select public.anular_medalha(%L, null)$$, (select v from t_ids where k='med1')), 'motivo');
select public.anular_medalha((select v from t_ids where k='med1'), 'errei a semana');
select pg_temp.checa((select status from public.medalhas where id = (select v from t_ids where k='med1')) = 'anulada', 'anulada');
select public.conceder_medalha('aaaaaaaa-1111-0000-0000-000000000003', 'Rei da madeira', null, 'destaque_semana', (select ws from t_d));
select pg_temp.espera_erro($$delete from public.medalhas$$, 'permission denied');
select pg_temp.espera_erro($$update public.medalhas set titulo = 'x'$$, 'permission denied');
reset role;
select pg_temp.checa(pg_temp.fk_sem_indice(array['medalhas']) is null, 'FK sem índice em medalhas: ' || coalesce(pg_temp.fk_sem_indice(array['medalhas']),''));
select 'OK 0006' as resultado;
rollback;
