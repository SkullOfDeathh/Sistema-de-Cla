-- ===== 0004 ENTREGAS =====
reset role;
select public.semear_recursos_padrao((select a from t_cla));
select public.semear_recursos_padrao((select b from t_cla));
insert into t_ids select 'madeira', id from public.recursos where cla_id = (select a from t_cla) and chave = 'madeira';
insert into t_ids select 'sulfur', id from public.recursos where cla_id = (select a from t_cla) and chave = 'sulfur';
insert into t_ids select 'pedra', id from public.recursos where cla_id = (select a from t_cla) and chave = 'pedra';
insert into t_ids select 'madeiraB', id from public.recursos where cla_id = (select b from t_cla) and chave = 'madeira';
update public.recursos set ativo = false where id = (select v from t_ids where k='pedra');
set local role authenticated;
create temp table t_h(h text);
grant select on t_h to authenticated;
insert into t_h values (repeat('ab',32));

-- seguidor não registra
select pg_temp.como('aaaaaaaa-0000-0000-0000-000000000004');
select pg_temp.espera_erro(format($$select public.registrar_entrega(jsonb_build_array(jsonb_build_object('recurso_id',%L,'qtd',10)))$$, (select v from t_ids where k='madeira')), 'só membros');
-- membro A3 registra (itens repetidos somam)
select pg_temp.como('aaaaaaaa-0000-0000-0000-000000000003');
insert into t_ids select 'e1', public.registrar_entrega(
  jsonb_build_array(jsonb_build_object('recurso_id',(select v from t_ids where k='madeira'),'qtd',100),
                    jsonb_build_object('recurso_id',(select v from t_ids where k='madeira'),'qtd',50),
                    jsonb_build_object('recurso_id',(select v from t_ids where k='sulfur'),'qtd',20)),
  (select a from t_cla)::text || '/aaaaaaaa-0000-0000-0000-000000000003/p1.png', (select h from t_h), '{"confianca":80}', 'aaaaaaaa-1111-0000-0000-000000000002');
select pg_temp.checa((select jsonb_array_length(itens) = 2 and (select sum((x->>'qtd')::int) from jsonb_array_elements(itens) x) = 170
  from public.entregas where id = (select v from t_ids where k='e1')), 'itens repetidos somados');
select pg_temp.checa((select status = 'pendente' and not print_repetido and membro_id = 'aaaaaaaa-1111-0000-0000-000000000003'
  from public.entregas where id = (select v from t_ids where k='e1')), 'nasce pendente, ficha do autor');
-- validação de itens
select pg_temp.espera_erro($$select public.registrar_entrega('[]')$$, 'itens');
select pg_temp.espera_erro($$select public.registrar_entrega('{"a":1}')$$, 'itens');
select pg_temp.espera_erro(format($$select public.registrar_entrega(jsonb_build_array(jsonb_build_object('recurso_id',%L,'qtd',0)))$$, (select v from t_ids where k='madeira')), 'quantidade');
select pg_temp.espera_erro(format($$select public.registrar_entrega(jsonb_build_array(jsonb_build_object('recurso_id',%L,'qtd',1.5)))$$, (select v from t_ids where k='madeira')), 'quantidade');
select pg_temp.espera_erro(format($$select public.registrar_entrega(jsonb_build_array(jsonb_build_object('recurso_id',%L,'qtd',5)))$$, (select v from t_ids where k='madeiraB')), 'recurso');
select pg_temp.espera_erro(format($$select public.registrar_entrega(jsonb_build_array(jsonb_build_object('recurso_id',%L,'qtd',5)))$$, (select v from t_ids where k='pedra')), 'recurso');
select pg_temp.espera_erro(format($$select public.registrar_entrega(jsonb_build_array(jsonb_build_object('recurso_id',%L,'qtd',5)), 'outro/x.png')$$, (select v from t_ids where k='madeira')), 'print');
select pg_temp.espera_erro(format($$select public.registrar_entrega(jsonb_build_array(jsonb_build_object('recurso_id',%L,'qtd',5)), null, 'naoehash')$$, (select v from t_ids where k='madeira')), 'hash');
select pg_temp.espera_erro(format($$select public.registrar_entrega(jsonb_build_array(jsonb_build_object('recurso_id',%L,'qtd',5)), null, null, null, 'bbbbbbbb-1111-0000-0000-000000000001')$$, (select v from t_ids where k='madeira')), 'recebido_por');
-- print repetido (mesmo hash) é sinalizado, não bloqueado
select pg_temp.como('aaaaaaaa-0000-0000-0000-000000000006');
insert into t_ids select 'e2', public.registrar_entrega(jsonb_build_array(jsonb_build_object('recurso_id',(select v from t_ids where k='madeira'),'qtd',10)), null, upper((select h from t_h)));
select pg_temp.checa((select print_repetido from public.entregas where id = (select v from t_ids where k='e2')), 'print repetido sinalizado');
-- leitura: membro vê só as suas; oficial vê todas; B nada
select pg_temp.checa((select count(*) from public.entregas) = 1, 'recruta vê só a própria entrega');
select pg_temp.como('aaaaaaaa-0000-0000-0000-000000000002');
select pg_temp.checa((select count(*) from public.entregas) = 2, 'oficial vê todas');
select pg_temp.como('bbbbbbbb-0000-0000-0000-000000000001');
select pg_temp.checa((select count(*) from public.entregas) = 0, 'B não vê entregas de A');
select pg_temp.espera_erro(format($$select public.decidir_entrega(%L, true)$$, (select v from t_ids where k='e1')), 'não encontrada');
-- decidir: membro sem permissão; autor não decide a própria; recusar exige motivo
select pg_temp.como('aaaaaaaa-0000-0000-0000-000000000003');
select pg_temp.espera_erro(format($$select public.decidir_entrega(%L, true)$$, (select v from t_ids where k='e1')), 'sem permissão');
select pg_temp.como('aaaaaaaa-0000-0000-0000-000000000002');
insert into t_ids select 'e3', public.registrar_entrega(jsonb_build_array(jsonb_build_object('recurso_id',(select v from t_ids where k='sulfur'),'qtd',7)));
select pg_temp.espera_erro(format($$select public.decidir_entrega(%L, true)$$, (select v from t_ids where k='e3')), 'própria');
select pg_temp.espera_erro(format($$select public.decidir_entrega(%L, false)$$, (select v from t_ids where k='e2')), 'motivo');
select public.decidir_entrega((select v from t_ids where k='e1'), true);
select public.decidir_entrega((select v from t_ids where k='e2'), false, 'print repetido');
select pg_temp.espera_erro(format($$select public.decidir_entrega(%L, true)$$, (select v from t_ids where k='e1')), 'pendente');
select pg_temp.checa((select status from public.entregas where id = (select v from t_ids where k='e1')) = 'aprovado', 'aprovada');
-- líder supremo pode aprovar a própria
select pg_temp.como('aaaaaaaa-0000-0000-0000-000000000001');
insert into t_ids select 'e4', public.registrar_entrega(jsonb_build_array(jsonb_build_object('recurso_id',(select v from t_ids where k='sulfur'),'qtd',3)));
select public.decidir_entrega((select v from t_ids where k='e4'), true);
-- corrigir: autor corrige a própria pendente → nova pendente, antiga anulada
select pg_temp.como('aaaaaaaa-0000-0000-0000-000000000002');
select pg_temp.espera_erro(format($$select public.corrigir_entrega(%L, '[]', 'x')$$, (select v from t_ids where k='e3')), 'itens');
select pg_temp.espera_erro(format($$select public.corrigir_entrega(%L, jsonb_build_array(jsonb_build_object('recurso_id',%L,'qtd',8)), null)$$, (select v from t_ids where k='e3'), (select v from t_ids where k='sulfur')), 'motivo');
insert into t_ids select 'e3b', public.corrigir_entrega((select v from t_ids where k='e3'), jsonb_build_array(jsonb_build_object('recurso_id',(select v from t_ids where k='sulfur'),'qtd',8)), 'digitei errado');
select pg_temp.checa((select status from public.entregas where id = (select v from t_ids where k='e3')) = 'anulado', 'antiga anulada');
select pg_temp.checa((select status = 'pendente' and corrige_id = (select v from t_ids where k='e3') from public.entregas where id = (select v from t_ids where k='e3b')), 'nova pendente com corrige_id');
-- oficial corrige a aprovada de A3 → nova já aprovada
insert into t_ids select 'e1b', public.corrigir_entrega((select v from t_ids where k='e1'), jsonb_build_array(jsonb_build_object('recurso_id',(select v from t_ids where k='madeira'),'qtd',140)), 'contei de novo');
select pg_temp.checa((select status = 'aprovado' and membro_id = 'aaaaaaaa-1111-0000-0000-000000000003' and data = (select data from public.entregas where id = (select v from t_ids where k='e1'))
  from public.entregas where id = (select v from t_ids where k='e1b')), 'correção da liderança já sai aprovada, mesma ficha/dia');
select pg_temp.espera_erro(format($$select public.corrigir_entrega(%L, jsonb_build_array(jsonb_build_object('recurso_id',%L,'qtd',1)), 'de novo')$$, (select v from t_ids where k='e1'), (select v from t_ids where k='madeira')), 'anulada');
-- membro comum não corrige aprovada (nem a própria)
select pg_temp.como('aaaaaaaa-0000-0000-0000-000000000003');
select pg_temp.espera_erro(format($$select public.corrigir_entrega(%L, jsonb_build_array(jsonb_build_object('recurso_id',%L,'qtd',999)), 'quero mais')$$, (select v from t_ids where k='e1b'), (select v from t_ids where k='madeira')), 'sem permissão');
-- anular: autor anula a própria pendente
insert into t_ids select 'e5', public.registrar_entrega(jsonb_build_array(jsonb_build_object('recurso_id',(select v from t_ids where k='madeira'),'qtd',1)));
select public.anular_entrega((select v from t_ids where k='e5'), 'lancei sem querer');
select pg_temp.checa((select status from public.entregas where id = (select v from t_ids where k='e5')) = 'anulado', 'autor anulou a pendente');
select pg_temp.espera_erro(format($$select public.anular_entrega(%L, 'x')$$, (select v from t_ids where k='e1b')), 'sem permissão');
-- nada se apaga / nada se escreve direto
select pg_temp.espera_erro($$delete from public.entregas$$, 'permission denied');
select pg_temp.espera_erro($$update public.entregas set status = 'aprovado'$$, 'permission denied');
select pg_temp.espera_erro(format($$insert into public.entregas(cla_id,membro_id,itens) values ((select a from t_cla),'aaaaaaaa-1111-0000-0000-000000000003','[]')$$), 'permission denied');
select pg_temp.checa((select count(*) from public.eventos where tabela = 'entregas') = 0, 'membro comum não lê eventos');
reset role;
select pg_temp.checa((select count(*) from public.eventos where tabela = 'entregas') >= 9, 'eventos de entregas registrados');
select pg_temp.checa(pg_temp.fk_sem_indice(array['entregas']) is null, 'FK sem índice em entregas: ' || coalesce(pg_temp.fk_sem_indice(array['entregas']),''));
