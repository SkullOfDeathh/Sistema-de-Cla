-- ===== 0003 METAS =====
reset role;
select public.semear_recursos_padrao((select a from t_cla));
select public.semear_recursos_padrao((select b from t_cla));
insert into t_ids select 'madeira', id from public.recursos where cla_id = (select a from t_cla) and chave = 'madeira';
insert into t_ids select 'sulfur', id from public.recursos where cla_id = (select a from t_cla) and chave = 'sulfur';
insert into t_ids select 'madeiraB', id from public.recursos where cla_id = (select b from t_cla) and chave = 'madeira';
set local role authenticated;
-- membro comum não define meta; nem por tabela
select pg_temp.como('aaaaaaaa-0000-0000-0000-000000000003');
select pg_temp.espera_erro(format($$select public.definir_meta('semanal',%L,100)$$, (select v from t_ids where k='madeira')), 'sem permissão');
select pg_temp.espera_erro(format($$insert into public.metas(cla_id,periodo,recurso_id,quantidade) values ((select a from t_cla),'semanal',%L,1)$$, (select v from t_ids where k='madeira')), 'permission denied');
-- vice define: todos=1000, elite=2000 (semanal); diária 300
select pg_temp.como('aaaaaaaa-0000-0000-0000-000000000005');
insert into t_ids select 'm1', public.definir_meta('semanal', (select v from t_ids where k='madeira'), 1000);
insert into t_ids select 'm2', public.definir_meta('semanal', (select v from t_ids where k='madeira'), 2000, 'elite');
insert into t_ids select 'm3', public.definir_meta('diaria', (select v from t_ids where k='madeira'), 300);
select pg_temp.espera_erro(format($$select public.definir_meta('mensal',%L,1)$$, (select v from t_ids where k='madeira')), 'período');
select pg_temp.espera_erro(format($$select public.definir_meta('semanal',%L,-1)$$, (select v from t_ids where k='madeira')), 'quantidade');
select pg_temp.espera_erro(format($$select public.definir_meta('semanal',%L,1,'todos',public.hoje_br() - 10)$$, (select v from t_ids where k='madeira')), 'passado');
select pg_temp.espera_erro(format($$select public.definir_meta('semanal',%L,1)$$, (select v from t_ids where k='madeiraB')), 'recurso não encontrado');
-- grupo específico tem prioridade; sem meta = 0
reset role;
select pg_temp.checa(public.meta_vigente((select a from t_cla), (select v from t_ids where k='madeira'), 'elite', 'semanal', public.hoje_br()) = 2000, 'elite usa a meta do grupo');
select pg_temp.checa(public.meta_vigente((select a from t_cla), (select v from t_ids where k='madeira'), 'casual', 'semanal', public.hoje_br()) = 1000, 'casual usa a meta de todos');
select pg_temp.checa(public.meta_vigente((select a from t_cla), (select v from t_ids where k='sulfur'), 'casual', 'semanal', public.hoje_br()) = 0, 'sem meta = 0');
set local role authenticated;
-- nova meta futura não muda a atual; histórico guardado
select pg_temp.como('aaaaaaaa-0000-0000-0000-000000000005');
select public.definir_meta('semanal', (select v from t_ids where k='madeira'), 5000, 'todos', public.hoje_br() + 7);
select pg_temp.checa((select quantidade from public.metas_atuais() where recurso_id = (select v from t_ids where k='madeira') and grupo='todos' and periodo='semanal') = 1000, 'meta futura ainda não vale');
select public.definir_meta('semanal', (select v from t_ids where k='madeira'), 1500);
select pg_temp.checa((select quantidade from public.metas_atuais() where recurso_id = (select v from t_ids where k='madeira') and grupo='todos' and periodo='semanal') = 1500, 'meta nova vale');
select pg_temp.checa((select count(*) from public.metas where recurso_id = (select v from t_ids where k='madeira')) = 5, 'histórico preservado');
select pg_temp.checa(exists (select 1 from public.eventos where tabela = 'metas'), 'evento de meta');
-- membro lê metas; seguidor e B não
select pg_temp.como('aaaaaaaa-0000-0000-0000-000000000003');
select pg_temp.checa((select count(*) from public.metas_atuais()) = 3, 'membro vê 3 metas atuais');
select pg_temp.espera_erro($$update public.metas set quantidade = 1$$, 'permission denied');
select pg_temp.espera_erro($$delete from public.metas$$, 'permission denied');
select pg_temp.como('aaaaaaaa-0000-0000-0000-000000000004');
select pg_temp.checa((select count(*) from public.metas) = 0 and (select count(*) from public.metas_atuais()) = 0, 'seguidor não vê metas');
select pg_temp.como('bbbbbbbb-0000-0000-0000-000000000001');
select pg_temp.checa((select count(*) from public.metas) = 0 and (select count(*) from public.metas_atuais()) = 0, 'B não vê metas de A');
select pg_temp.espera_erro($$select public.meta_vigente(gen_random_uuid(), gen_random_uuid(), 'x', 'semanal', public.hoje_br())$$, 'permission denied');
reset role;
select pg_temp.checa(pg_temp.fk_sem_indice(array['metas']) is null, 'FK sem índice em metas: ' || coalesce(pg_temp.fk_sem_indice(array['metas']),''));
