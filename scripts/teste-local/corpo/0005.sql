-- ===== 0005 AUSÊNCIA, STATUS, RANKING, MINHA SITUAÇÃO =====
reset role;
select public.semear_recursos_padrao((select a from t_cla));
insert into t_ids select 'madeira', id from public.recursos where cla_id = (select a from t_cla) and chave = 'madeira';
insert into t_ids select 'sulfur', id from public.recursos where cla_id = (select a from t_cla) and chave = 'sulfur';
create temp table t_d as select public.hoje_br() as hoje, public.inicio_semana(public.hoje_br()) as ws;
grant select on t_d to authenticated;
-- entregas de teste direto (como dono do banco)
create function pg_temp.ent(p_membro text, p_data date, p_qtd int, p_status text, p_rec text default 'madeira') returns void language sql as $f$
  insert into public.entregas(cla_id, membro_id, data, itens, status)
  values ((select a from t_cla), p_membro::uuid, p_data,
          jsonb_build_array(jsonb_build_object('recurso_id', (select v from t_ids where k = p_rec), 'qtd', p_qtd)), p_status)
$f$;
select pg_temp.ent('aaaaaaaa-1111-0000-0000-000000000003', (select hoje from t_d), 100, 'aprovado');
select pg_temp.ent('aaaaaaaa-1111-0000-0000-000000000006', (select hoje from t_d) - 4, 50, 'aprovado');
select pg_temp.ent('aaaaaaaa-1111-0000-0000-000000000002', (select hoje from t_d) - 8, 70, 'aprovado');
select pg_temp.ent('aaaaaaaa-1111-0000-0000-000000000002', (select hoje from t_d), 999, 'pendente');
select pg_temp.ent('aaaaaaaa-1111-0000-0000-000000000001', (select hoje from t_d) - 5, 10, 'aprovado');
insert into public.ausencias(cla_id, membro_id, de, ate, motivo)
values ((select a from t_cla), 'aaaaaaaa-1111-0000-0000-000000000005', (select hoje from t_d) - 10, (select hoje from t_d) + 2, 'viagem'),
       ((select a from t_cla), 'aaaaaaaa-1111-0000-0000-000000000001', (select hoje from t_d) - 4, (select hoje from t_d) - 2, 'prova');
set local role authenticated;

-- status_membros: só liderança
select pg_temp.como('aaaaaaaa-0000-0000-0000-000000000003');
select pg_temp.espera_erro($$select * from public.status_membros()$$, 'sem permissão');
select pg_temp.como('aaaaaaaa-0000-0000-0000-000000000005');
create temp table t_st as select * from public.status_membros();
select pg_temp.checa((select status from t_st where membro_id = 'aaaaaaaa-1111-0000-0000-000000000003') = 'ativo', 'A3 ativo');
select pg_temp.checa((select status from t_st where membro_id = 'aaaaaaaa-1111-0000-0000-000000000006') = 'risco', 'A6 risco (4 dias)');
select pg_temp.checa((select status from t_st where membro_id = 'aaaaaaaa-1111-0000-0000-000000000002') = 'inativo', 'A2 inativo (pendente não conta)');
select pg_temp.checa((select status = 'ausente' and ausente_ate = (select hoje from t_d) + 2 from t_st where membro_id = 'aaaaaaaa-1111-0000-0000-000000000005'), 'A5 ausente');
select pg_temp.checa((select status = 'ativo' and dias_sem_entrega = 2 from t_st where membro_id = 'aaaaaaaa-1111-0000-0000-000000000001'), 'ausência pausa a contagem (A1: 5 dias - 3 ausente = 2)');
select pg_temp.checa((select count(*) from t_st) = 5, 'só fichas do clã A');
drop table t_st;
-- config do clã muda os limites
reset role;
update public.clas set config = jsonb_set(config, '{dias_risco}', '2') where id = (select a from t_cla);
set local role authenticated;
select pg_temp.checa((select status from public.status_membros() where membro_id = 'aaaaaaaa-1111-0000-0000-000000000001') = 'risco', 'dias_risco=2 → A1 em risco');
select pg_temp.como('bbbbbbbb-0000-0000-0000-000000000001');
select pg_temp.checa((select count(*) from public.status_membros()) = 2, 'B só vê o próprio clã');

-- avisar_ausencia
select pg_temp.como('aaaaaaaa-0000-0000-0000-000000000004');
select pg_temp.espera_erro($$select public.avisar_ausencia(public.hoje_br(), public.hoje_br() + 3, 'x')$$, 'só membros');
select pg_temp.como('aaaaaaaa-0000-0000-0000-000000000006');
select pg_temp.espera_erro($$select public.avisar_ausencia(public.hoje_br() + 3, public.hoje_br(), 'x')$$, 'data');
select pg_temp.espera_erro($$select public.avisar_ausencia(public.hoje_br(), public.hoje_br() + 40, 'x')$$, '30 dias');
select pg_temp.espera_erro($$select public.avisar_ausencia(public.hoje_br() - 10, public.hoje_br(), 'x')$$, 'passado');
insert into t_ids select 'aus6', public.avisar_ausencia(public.hoje_br(), public.hoje_br() + 3, 'trabalho');
select pg_temp.espera_erro($$select public.avisar_ausencia(public.hoje_br() + 1, public.hoje_br() + 2, 'x')$$, 'já tem ausência');
select pg_temp.checa((public.minha_situacao()->>'status') = 'ausente', 'A6 ausente agora');
select pg_temp.checa((select count(*) from public.ausencias) = 1, 'membro vê só a própria ausência');
select public.cancelar_ausencia((select v from t_ids where k='aus6'), 'voltei');
select pg_temp.checa((public.minha_situacao()->>'status') = 'risco', 'cancelou: volta a risco');
select pg_temp.como('aaaaaaaa-0000-0000-0000-000000000003');
select pg_temp.espera_erro(format($$select public.cancelar_ausencia(%L)$$, (select v from t_ids where k='aus6')), 'sem permissão');
select pg_temp.espera_erro($$delete from public.ausencias$$, 'permission denied');
select pg_temp.espera_erro($$update public.ausencias set ate = current_date$$, 'permission denied');

-- ranking (só aprovadas) — semana que vem, para não misturar com hoje
reset role;
select pg_temp.ent('aaaaaaaa-1111-0000-0000-000000000003', (select ws from t_d) + 7, 30, 'aprovado', 'sulfur');
select pg_temp.ent('aaaaaaaa-1111-0000-0000-000000000003', (select ws from t_d) + 9, 20, 'aprovado');
select pg_temp.ent('aaaaaaaa-1111-0000-0000-000000000006', (select ws from t_d) + 8, 500, 'aprovado');
select pg_temp.ent('aaaaaaaa-1111-0000-0000-000000000006', (select ws from t_d) + 8, 9000, 'recusado');
select pg_temp.ent('aaaaaaaa-1111-0000-0000-000000000005', (select ws from t_d) + 8, 9000, 'anulado');
set local role authenticated;
select pg_temp.como('aaaaaaaa-0000-0000-0000-000000000003');
select pg_temp.checa((select array_agg(nick order by posicao, nick) from public.ranking('dia', (select ws from t_d) + 8)) = array['Recruta'], 'ranking do dia');
select pg_temp.checa((select total from public.ranking('dia', (select ws from t_d) + 8)) = 500, 'recusada/anulada não contam');
select pg_temp.checa((select array_agg(nick order by posicao) from public.ranking('semana', (select ws from t_d) + 10)) = array['Recruta','Comum'], 'ranking da semana');
select pg_temp.checa((select total = 50 and jsonb_array_length(itens) = 2 from public.ranking('semana', (select ws from t_d) + 7) where nick = 'Comum'), 'semana soma por recurso');
select pg_temp.espera_erro($$select * from public.ranking('mes', null)$$, 'período');
select pg_temp.como('aaaaaaaa-0000-0000-0000-000000000004');
select pg_temp.espera_erro($$select * from public.ranking('semana', null)$$, 'só membros');
select pg_temp.como('bbbbbbbb-0000-0000-0000-000000000001');
select pg_temp.checa((select count(*) from public.ranking('semana', (select ws from t_d) + 7)) = 0, 'B não vê ranking de A');

-- minha_situacao com meta semanal
select pg_temp.como('aaaaaaaa-0000-0000-0000-000000000005');
select public.definir_meta('semanal', (select v from t_ids where k='madeira'), 1000);
select pg_temp.como('aaaaaaaa-0000-0000-0000-000000000003');
create temp table t_s as select public.minha_situacao() s;
select pg_temp.checa((select s->>'periodo' = 'semanal' and (s->>'inicio')::date = (select ws from t_d) from t_s), 'situação semanal');
select pg_temp.checa((select (i->>'meta')::int = 1000 and (i->>'feito')::int = 100 and (i->>'falta')::int = 900
  from t_s, jsonb_array_elements(s->'itens') i where i->>'recurso_id' = (select v::text from t_ids where k='madeira')), 'meta 1000, feito 100, falta 900');
-- diária
reset role;
update public.clas set config = jsonb_set(config, '{meta_periodo}', '"diaria"') where id = (select a from t_cla);
set local role authenticated;
select pg_temp.checa((public.minha_situacao()->>'periodo') = 'diaria' and (public.minha_situacao()->>'inicio')::date = (select hoje from t_d), 'situação diária');
select pg_temp.checa((select (i->>'meta')::int from jsonb_array_elements(public.minha_situacao()->'itens') i
  where i->>'recurso_id' = (select v::text from t_ids where k='madeira')) = 0, 'sem meta diária definida = 0');
select pg_temp.como('aaaaaaaa-0000-0000-0000-000000000004');
select pg_temp.espera_erro($$select public.minha_situacao()$$, 'só membros');
reset role;
select pg_temp.checa(pg_temp.fk_sem_indice(array['ausencias']) is null, 'FK sem índice em ausencias: ' || coalesce(pg_temp.fk_sem_indice(array['ausencias']),''));
