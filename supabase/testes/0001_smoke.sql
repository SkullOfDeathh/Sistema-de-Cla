-- Smoke test 0001 — rodar inteiro (psql ou execute_sql): termina em ROLLBACK, não deixa dados.
-- Sucesso = última linha 'OK 0001'. Qualquer 'FALHOU: ...' (RAISE EXCEPTION) indica o caso quebrado.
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

-- ===== 0001 FUNDAÇÃO =====
-- seguidor não vê membros, patentes, permissões de patente
select pg_temp.como('aaaaaaaa-0000-0000-0000-000000000004');
select pg_temp.checa((select count(*) from public.membros_publico) = 0, 'seguidor não vê membros_publico');
select pg_temp.checa((select count(*) from public.membros) = 0, 'seguidor não vê membros');
select pg_temp.checa((select count(*) from public.patentes) = 0, 'seguidor não vê patentes');
select pg_temp.checa((select count(*) from public.patente_permissoes) = 0, 'seguidor não vê patente_permissoes');
select pg_temp.checa((select count(*) from public.eventos) = 0, 'seguidor não vê eventos');
select pg_temp.checa(public.minhas_permissoes() = '{}', 'seguidor sem permissões');

-- membro comum vê o clã (membros_ver), sem ID dos outros; recruta só vê a si mesmo
select pg_temp.como('aaaaaaaa-0000-0000-0000-000000000003');
select pg_temp.checa((select count(*) from public.membros_publico) = 5, 'membro vê os 5 do clã A');
select pg_temp.checa((select count(*) from public.membros_publico where id_oxide is not null) = 1, 'membro só vê o próprio ID');
select pg_temp.checa((select count(*) from public.membros) = 1, 'membro comum só lê a própria ficha na tabela');
select pg_temp.como('aaaaaaaa-0000-0000-0000-000000000006');
select pg_temp.checa((select count(*) from public.membros_publico) = 1, 'recruta (sem membros_ver) só vê a si');

-- isolamento entre clãs
select pg_temp.como('bbbbbbbb-0000-0000-0000-000000000001');
select pg_temp.checa((select count(*) from public.membros_publico) = 2, 'líder B vê só os 2 de B');
select pg_temp.checa((select count(*) from public.membros where cla_id = (select a from t_cla)) = 0, 'B não lê fichas de A');
select pg_temp.checa((select count(*) from public.patentes where cla_id = (select a from t_cla)) = 0, 'B não lê patentes de A');

-- código de entrada: gerar, usar uma vez, não reutilizar, vencido não vale, de outro clã não vale
select pg_temp.como('aaaaaaaa-0000-0000-0000-000000000003');
select pg_temp.espera_erro($$select public.gerar_codigo_entrada()$$, 'sem permissão');
select pg_temp.como('aaaaaaaa-0000-0000-0000-000000000002');
create temp table t_cod(k text primary key, c text);
grant select, insert on t_cod to authenticated;
insert into t_cod select 'c1', public.gerar_codigo_entrada();
insert into t_cod select 'c2', public.gerar_codigo_entrada();
insert into t_cod select 'venc', public.gerar_codigo_entrada();
select pg_temp.como('bbbbbbbb-0000-0000-0000-000000000001');
insert into t_cod select 'b', public.gerar_codigo_entrada();
reset role;
update public.codigos_entrada set expira_em = now() - interval '1 minute' where codigo = (select c from t_cod where k='venc');
set local role authenticated;
select pg_temp.como('aaaaaaaa-0000-0000-0000-000000000004');
select pg_temp.espera_erro(format($$select public.pedir_promocao(%L,'30000004','Seg')$$, (select c from t_cod where k='venc')), 'vencido');
select pg_temp.espera_erro(format($$select public.pedir_promocao(%L,'30000004','Seg')$$, (select c from t_cod where k='b')), 'inválido');
insert into t_ids select 'ped4', public.pedir_promocao((select lower(c) from t_cod where k='c1'), '30000004', 'Seg');
select pg_temp.como('aaaaaaaa-0000-0000-0000-000000000007');
select pg_temp.espera_erro(format($$select public.pedir_promocao(%L,'30000007','Seg2')$$, (select c from t_cod where k='c1')), 'usado');
-- membro não pede promoção de novo
select pg_temp.como('aaaaaaaa-0000-0000-0000-000000000003');
select pg_temp.espera_erro(format($$select public.pedir_promocao(%L,'30000003','X')$$, (select c from t_cod where k='c2')), 'já é membro');

-- seguidor vê o próprio pedido, mas NÃO a coluna blacklist
reset role;
select public.gravar_validacao_promocao((select v from t_ids where k='ped4'), 'pendente', '{"total":2}');
set local role authenticated;
select pg_temp.como('aaaaaaaa-0000-0000-0000-000000000004');
select pg_temp.checa((select count(*) from public.pedidos_promocao) = 1, 'seguidor vê o próprio pedido');
select pg_temp.espera_erro($$select blacklist from public.pedidos_promocao$$, 'permission denied');
select pg_temp.checa((select count(*) from public.pedidos_promocao_lideranca) = 0, 'seguidor não lê a view da liderança');
-- oficial lê o resumo pela view da liderança
select pg_temp.como('aaaaaaaa-0000-0000-0000-000000000002');
select pg_temp.checa((select (blacklist->>'total')::int from public.pedidos_promocao_lideranca where id = (select v from t_ids where k='ped4')) = 2,
  'oficial lê blacklist na view da liderança');
select pg_temp.como('bbbbbbbb-0000-0000-0000-000000000001');
select pg_temp.checa((select count(*) from public.pedidos_promocao_lideranca) = 0, 'líder B não vê pedidos de A');

-- decidir_promocao recusa sem validação 'valido'
select pg_temp.como('aaaaaaaa-0000-0000-0000-000000000003');
select pg_temp.espera_erro(format($$select public.decidir_promocao(%L, true)$$, (select v from t_ids where k='ped4')), 'sem permissão');
select pg_temp.como('aaaaaaaa-0000-0000-0000-000000000002');
select pg_temp.espera_erro(format($$select public.decidir_promocao(%L, true)$$, (select v from t_ids where k='ped4')), 'não validado');
reset role;
select public.gravar_validacao_promocao((select v from t_ids where k='ped4'), 'invalido', null);
set local role authenticated;
select pg_temp.espera_erro(format($$select public.decidir_promocao(%L, true)$$, (select v from t_ids where k='ped4')), 'não validado');
reset role;
select public.gravar_validacao_promocao((select v from t_ids where k='ped4'), 'valido', '{"total":0}');
set local role authenticated;
insert into t_ids select 'm4', public.decidir_promocao((select v from t_ids where k='ped4'), true);
select pg_temp.checa((select v from t_ids where k='m4') is not null, 'aprovou com ID válido');
select pg_temp.como('aaaaaaaa-0000-0000-0000-000000000004');
select pg_temp.checa(public.sou_membro(), 'A4 virou membro');
-- ID com ficha ativa não é tomado por outra conta
select pg_temp.como('aaaaaaaa-0000-0000-0000-000000000007');
insert into t_ids select 'ped7', public.pedir_promocao((select c from t_cod where k='c2'), '10000001', 'Impostor');
reset role;
select public.gravar_validacao_promocao((select v from t_ids where k='ped7'), 'valido', null);
set local role authenticated;
select pg_temp.como('aaaaaaaa-0000-0000-0000-000000000002');
select pg_temp.espera_erro(format($$select public.decidir_promocao(%L, true)$$, (select v from t_ids where k='ped7')), 'ficha ativa');

-- líder supremo intocável
select pg_temp.como('aaaaaaaa-0000-0000-0000-000000000005');
select pg_temp.espera_erro($$select public.editar_ficha('aaaaaaaa-1111-0000-0000-000000000001', p_status => 'saiu')$$, 'líder supremo');
select pg_temp.espera_erro($$select public.editar_ficha('aaaaaaaa-1111-0000-0000-000000000001', p_nick => 'x')$$, 'líder supremo');
select pg_temp.espera_erro(format($$select public.editar_ficha('aaaaaaaa-1111-0000-0000-000000000003', p_patente => %L)$$,
  (select id from public.patentes where cla_id = (select a from t_cla) and lider_supremo)), 'única');
select pg_temp.espera_erro(format($$select public.salvar_permissoes_patente(%L, '{}')$$,
  (select id from public.patentes where cla_id = (select a from t_cla) and lider_supremo)), 'líder supremo');
-- vice não consegue desativar a patente do supremo (policy) nem tirar os poderes do dono
update public.patentes set ativa = false where cla_id = (select a from t_cla) and lider_supremo;
reset role;
select pg_temp.checa((select ativa from public.patentes where cla_id = (select a from t_cla) and lider_supremo), 'patente do supremo segue ativa');
update public.patentes set ativa = false where cla_id = (select a from t_cla) and lider_supremo;
set local role authenticated;
select pg_temp.como('aaaaaaaa-0000-0000-0000-000000000001');
select pg_temp.checa(public.tem_permissao('config_cla'), 'supremo mantém poderes mesmo com patente desativada');
reset role;
update public.patentes set ativa = true where cla_id = (select a from t_cla) and lider_supremo;
set local role authenticated;

-- seguidor não muda o próprio papel; ninguém apaga nada
select pg_temp.como('aaaaaaaa-0000-0000-0000-000000000007');
select pg_temp.espera_erro($$update public.perfis set papel = 'membro' where user_id = auth.uid()$$, 'permission denied');
update public.perfis set display_name = 'Novo nome' where user_id = auth.uid();
select pg_temp.como('aaaaaaaa-0000-0000-0000-000000000001');
select pg_temp.espera_erro($$delete from public.membros$$, 'permission denied');
select pg_temp.espera_erro($$delete from public.eventos$$, 'permission denied');
select pg_temp.espera_erro($$delete from public.pedidos_promocao$$, 'permission denied');
select pg_temp.espera_erro($$delete from public.codigos_entrada$$, 'permission denied');
select pg_temp.espera_erro($$delete from public.clas$$, 'permission denied');
select pg_temp.checa(not has_table_privilege('authenticated','public.membros_publico','delete')
  and not has_table_privilege('authenticated','public.pedidos_promocao_lideranca','update'), 'views só leitura');
select pg_temp.espera_erro($$insert into public.membros(cla_id,id_oxide,nick) values ((select a from t_cla),'99999999','x')$$, 'permission denied');
select pg_temp.espera_erro($$update public.clas set slug = 'outro' $$, 'permission denied');
-- internas fechadas
select pg_temp.espera_erro($$select public.criar_cla('x','x','x',null)$$, 'permission denied');
select pg_temp.espera_erro($$select public.registrar_evento('a','b','c',null)$$, 'permission denied');
select pg_temp.espera_erro($$select public.gravar_validacao_promocao(gen_random_uuid(),'valido',null)$$, 'permission denied');
-- anon não chama RPC e não lê dados
set local role anon;
select set_config('request.jwt.claims', '{"role":"anon"}', true);
select pg_temp.espera_erro($$select public.minhas_permissoes()$$, 'permission denied');
select pg_temp.espera_erro($$select * from public.membros$$, 'permission denied');
reset role;
-- toda FK das tabelas da fundação tem índice
select pg_temp.checa(pg_temp.fk_sem_indice(array['clas','patentes','patente_permissoes','perfis','membros','membros_nicks',
  'codigos_entrada','pedidos_promocao','eventos']) is null,
  'FK sem índice: ' || pg_temp.fk_sem_indice(array['clas','patentes','patente_permissoes','perfis','membros','membros_nicks',
  'codigos_entrada','pedidos_promocao','eventos']));
select 'OK 0001' as resultado;
rollback;
