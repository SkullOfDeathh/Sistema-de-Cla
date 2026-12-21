-- Smoke test 0007 — rodar inteiro (psql ou execute_sql): termina em ROLLBACK, não deixa dados.
-- Sucesso = última linha 'OK 0007'. Qualquer 'FALHOU: ...' (RAISE EXCEPTION) indica o caso quebrado.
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

-- ===== 0007 VIRADA DA SEMANA E TEXTO DE COBRANÇA =====
reset role;
select public.semear_recursos_padrao((select a from t_cla));
insert into t_ids select 'madeira', id from public.recursos where cla_id = (select a from t_cla) and chave = 'madeira';
insert into t_ids select 'sulfur', id from public.recursos where cla_id = (select a from t_cla) and chave = 'sulfur';
create function pg_temp.ent(p_membro text, p_data date, p_qtd int, p_status text, p_rec text default 'madeira', p_rep boolean default false) returns void language sql as $f$
  insert into public.entregas(cla_id, membro_id, data, itens, status, print_repetido)
  values ((select a from t_cla), p_membro::uuid, p_data,
          jsonb_build_array(jsonb_build_object('recurso_id', (select v from t_ids where k = p_rec), 'qtd', p_qtd)), p_status, p_rep)
$f$;
insert into public.metas(cla_id, periodo, recurso_id, quantidade, grupo, vigente_desde) values
 ((select a from t_cla), 'semanal', (select v from t_ids where k='madeira'), 1000, 'todos', public.hoje_br()),
 ((select a from t_cla), 'semanal', (select v from t_ids where k='sulfur'), 200, 'todos', public.hoje_br());
select pg_temp.ent('aaaaaaaa-1111-0000-0000-000000000003', public.hoje_br(), 400, 'aprovado');
select pg_temp.ent('aaaaaaaa-1111-0000-0000-000000000003', public.hoje_br(), 50, 'pendente', 'sulfur');
select pg_temp.ent('aaaaaaaa-1111-0000-0000-000000000006', public.hoje_br(), 10, 'pendente', 'madeira', true);
select pg_temp.ent('aaaaaaaa-1111-0000-0000-000000000005', public.hoje_br(), 1000, 'aprovado');
select pg_temp.ent('aaaaaaaa-1111-0000-0000-000000000005', public.hoje_br(), 200, 'aprovado', 'sulfur');
insert into public.ausencias(cla_id, membro_id, de, ate) values ((select a from t_cla), 'aaaaaaaa-1111-0000-0000-000000000002', public.hoje_br(), public.hoje_br() + 3);
set local role authenticated;

-- texto_cobranca: só liderança; membro do mesmo clã
select pg_temp.como('aaaaaaaa-0000-0000-0000-000000000003');
select pg_temp.espera_erro($$select public.texto_cobranca('aaaaaaaa-1111-0000-0000-000000000006')$$, 'sem permissão');
select pg_temp.como('bbbbbbbb-0000-0000-0000-000000000001');
select pg_temp.espera_erro($$select public.texto_cobranca('aaaaaaaa-1111-0000-0000-000000000003')$$, 'não encontrado');
select pg_temp.como('aaaaaaaa-0000-0000-0000-000000000005');
create temp table t_txt as select public.texto_cobranca('aaaaaaaa-1111-0000-0000-000000000003') t;
select pg_temp.checa((select t like 'Fala, Comum!%' and t like '%Madeira: 400 de 1000 (faltam 600)%' and t like '%Sulfur: 0 de 200 (faltam 200)%'
  and t like '%esperando aprovação%' and t like '%domingo%' from t_txt), 'texto com faltas: ' || (select t from t_txt));
select pg_temp.checa(public.texto_cobranca('aaaaaaaa-1111-0000-0000-000000000005') like '%meta batida%', 'texto de meta batida');
select pg_temp.checa(public.texto_cobranca('aaaaaaaa-1111-0000-0000-000000000002') like '%ausente até%', 'texto de ausente');
reset role;
update public.clas set config = jsonb_set(config, '{meta_periodo}', '"diaria"') where id = (select a from t_cla);
set local role authenticated;
select pg_temp.checa(public.texto_cobranca('aaaaaaaa-1111-0000-0000-000000000003') ilike '%não tem meta definida%', 'diária sem meta');
reset role;
update public.clas set config = jsonb_set(config, '{meta_periodo}', '"semanal"') where id = (select a from t_cla);
set local role authenticated;

-- checklist da virada
select pg_temp.como('aaaaaaaa-0000-0000-0000-000000000006');
select pg_temp.espera_erro($$select * from public.virada_semana_checklist()$$, 'sem permissão');
select pg_temp.como('aaaaaaaa-0000-0000-0000-000000000005');
create temp table t_ck as select * from public.virada_semana_checklist();
select pg_temp.checa((select not ok and qtd = 2 from t_ck where chave = 'entregas_pendentes'), 'checklist: 2 entregas pendentes');
select pg_temp.checa((select not ok and qtd = 1 from t_ck where chave = 'prints_repetidos'), 'checklist: 1 print repetido');
select pg_temp.checa((select ok from t_ck where chave = 'meta_proxima'), 'checklist: meta da próxima semana existe');
select pg_temp.checa((select count(*) from t_ck) >= 7, 'checklist completo');
select pg_temp.checa((select array_agg(ordem order by ordem) = array_agg(ordem order by chave) is not null from t_ck), 'tem ordem');
select pg_temp.como('bbbbbbbb-0000-0000-0000-000000000001');
select pg_temp.checa((select qtd from public.virada_semana_checklist() where chave = 'entregas_pendentes') = 0, 'B não conta pendências de A');
select 'OK 0007' as resultado;
select t from t_txt; select chave, ok, qtd, detalhe from t_ck;
rollback;
