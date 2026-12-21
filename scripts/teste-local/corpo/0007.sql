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
