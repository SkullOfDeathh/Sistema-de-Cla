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
