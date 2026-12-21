-- Smoke test 0002 — rodar inteiro (psql ou execute_sql): termina em ROLLBACK, não deixa dados.
-- Sucesso = última linha 'OK 0002'. Qualquer 'FALHOU: ...' (RAISE EXCEPTION) indica o caso quebrado.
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

-- ===== 0002 RECURSOS =====
reset role;
select public.semear_recursos_padrao((select a from t_cla));
select public.semear_recursos_padrao((select a from t_cla)); -- idempotente
set local role authenticated;
select pg_temp.como('aaaaaaaa-0000-0000-0000-000000000003');
select pg_temp.checa((select count(*) from public.recursos) = 5, 'membro vê os 5 recursos padrão');
select pg_temp.checa((select array_agg(chave order by ordem) from public.recursos) = array['madeira','pedra','metal','sulfur','gasolina'], 'chaves padrão');
select pg_temp.espera_erro($$select public.salvar_recurso(null,'Carvão','🪨',true)$$, 'sem permissão');
select pg_temp.espera_erro($$insert into public.recursos(cla_id,chave,nome) values ((select a from t_cla),'x','X')$$, 'permission denied');
select pg_temp.espera_erro($$delete from public.recursos$$, 'permission denied');
-- seguidor e outro clã não veem
select pg_temp.como('aaaaaaaa-0000-0000-0000-000000000004');
select pg_temp.checa((select count(*) from public.recursos) = 0, 'seguidor não vê recursos');
select pg_temp.como('bbbbbbbb-0000-0000-0000-000000000001');
select pg_temp.checa((select count(*) from public.recursos) = 0, 'B não vê recursos de A');
-- vice (farm_metas) cria, edita, desativa
select pg_temp.como('aaaaaaaa-0000-0000-0000-000000000005');
insert into t_ids select 'carvao', public.salvar_recurso(null, 'Carvão', '⚫', true);
select pg_temp.checa((select chave from public.recursos where id = (select v from t_ids where k='carvao')) = 'carvao', 'chave gerada do nome');
select public.salvar_recurso((select v from t_ids where k='carvao'), 'Carvão vegetal', null, false);
select pg_temp.checa((select not ativo and nome = 'Carvão vegetal' and icone = '⚫' from public.recursos where id = (select v from t_ids where k='carvao')), 'editou e desativou, ícone mantido');
select pg_temp.espera_erro($$select public.salvar_recurso(null,'Madeira',null,true)$$, 'já existe');
select pg_temp.espera_erro($$select public.salvar_recurso(null,'  ',null,true)$$, 'nome');
select pg_temp.checa(exists (select 1 from public.eventos where tabela = 'recursos' and acao = 'criar'), 'evento registrado');
-- B não edita recurso de A
select pg_temp.como('bbbbbbbb-0000-0000-0000-000000000001');
select pg_temp.espera_erro(format($$select public.salvar_recurso(%L,'Hack',null,true)$$, (select v from t_ids where k='carvao')), 'não encontrado');
-- internas fechadas
select pg_temp.espera_erro($$select public.semear_recursos_padrao(gen_random_uuid())$$, 'permission denied');
select pg_temp.checa(public.hoje_br() is not null and public.inicio_semana(date '2026-12-24') = date '2026-12-21', 'semana começa na segunda');
reset role;
select pg_temp.checa(pg_temp.fk_sem_indice(array['recursos']) is null, 'FK sem índice em recursos');
select 'OK 0002' as resultado;
rollback;
