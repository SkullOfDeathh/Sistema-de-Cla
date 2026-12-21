-- Smoke da central (C001). Roda tudo dentro de transação e desfaz no fim.
-- Uso: colar no SQL Editor do projeto central (ou execute_sql). Saída esperada: NOTICE 'C001 smoke OK'.
begin;
do $$
declare
  c1 uuid; c2 uuid; c3 uuid; s text; m uuid; o1 uuid; o2 uuid; r1 uuid; j jsonb; ok boolean; i int; k int;
  function_falhou boolean;
begin
  -- clãs de teste (segredo nunca é exibido)
  select cla_id, segredo into c1, s from central.registrar_cla('Smoke A', 'smoke-a', null);
  assert length(s) = 64, 'segredo deve ter 64 hex';
  assert (select segredo_hash from central.clas_sistema where id = c1)
         = encode(extensions.digest(s, 'sha256'), 'hex'), 'hash do segredo confere';
  select cla_id into c2 from central.registrar_cla('Smoke B', 'smoke-b', null);
  select cla_id into c3 from central.registrar_cla('Smoke C', 'smoke-c', null);
  insert into central.moderadores(nome) values ('smoke-mod') returning id into m;

  -- anon/authenticated sem acesso ao schema
  assert not has_schema_privilege('anon', 'central', 'usage'), 'anon sem usage';
  assert not has_schema_privilege('authenticated', 'central', 'usage'), 'authenticated sem usage';
  assert not has_table_privilege('authenticated', 'central.ocorrencias', 'select'), 'authenticated sem select';
  assert not has_function_privilege('anon', 'central.registrar_cla(text,text,text)', 'execute'), 'anon sem execute';

  -- cota: esgota o limite do dia (45) → a próxima reserva falha. Sem UPDATE/DELETE: tudo some no rollback.
  i := central.cfg_int('volsever_limite_dia', 45) - coalesce((select usadas from central.cota_diaria
         where dia = (now() at time zone 'utc')::date), 0);
  for k in 1..i loop
    assert central.reservar_cota(), 'reserva dentro do limite';
  end loop;
  assert not central.reservar_cota(), 'reserva além do limite deve falhar (sem cota)';
  assert (select usadas from central.cota_diaria where dia = (now() at time zone 'utc')::date)
         = central.cfg_int('volsever_limite_dia', 45), 'não passa do limite';

  -- cache: válido nunca volta a inválido; inválido reconsulta após 24h
  assert central.cache_id('99990001') = 'consultar';
  perform central.gravar_cache('99990001', true);
  perform central.gravar_cache('99990001', false);
  assert central.cache_id('99990001') = 'valido', 'válido é definitivo';
  perform central.gravar_cache('99990002', false);
  assert central.cache_id('99990002') = 'invalido', 'inválido recente fica em cache';
  insert into central.id_cache(id_oxide, valido, consultado_em) values ('99990009', false, now() - interval '25 hours');
  assert central.cache_id('99990009') = 'consultar', 'inválido velho reconsulta';

  -- ocorrência exige provas
  function_falhou := false;
  begin perform central.registrar_ocorrencia(c1, 'u1', '99990003', 'Nick', 'golpe', 'descrição de teste', '{}');
  exception when others then function_falhou := true; end;
  assert function_falhou, 'sem provas deve falhar';

  o1 := central.registrar_ocorrencia(c1, 'u1', '99990003', 'Nick', 'roubo_cofre', 'roubou o cofre inteiro', array['c1/print.png']);
  -- mesmo clã, mesmo ID, ativa → bloqueia duplicata
  function_falhou := false;
  begin perform central.registrar_ocorrencia(c1, 'u1', '99990003', 'Nick', 'golpe', 'de novo o mesmo cara', array['x.png']);
  exception when others then function_falhou := sqlerrm = 'ja_registrada'; end;
  assert function_falhou, 'duplicata ativa do mesmo clã bloqueada';
  o2 := central.registrar_ocorrencia(c2, 'u2', '99990003', 'Nick2', 'traicao', 'traiu na raid de ontem', array['c2/video.mp4']);

  j := central.consultar_blacklist('99990003');
  assert (j->>'total')::int = 2 and (j->>'relatadas')::int = 2 and (j->>'confirmadas')::int = 0, 'contagem relatadas';
  assert (j->>'clas_distintos')::int = 2, 'clãs distintos';
  assert not (j::text like '%autor_ref%') and not (j::text like '%c1/print.png%'), 'consulta não vaza autor nem caminho de prova';

  -- só moderador confirma
  perform central.moderar_ocorrencia(m, o1, 'confirmar', 'provas conferidas');
  j := central.consultar_blacklist('99990003');
  assert (j->>'confirmadas')::int = 1, 'confirmada pelo moderador';

  -- direito de resposta: contato não aparece na consulta
  insert into central.respostas(ocorrencia_id, cla_envio, texto, contato)
  values (o2, c3, 'eu não traí ninguém, tenho print', 'whats 11 9999-0000') returning id into r1;
  j := central.consultar_blacklist('99990003');
  assert not (j::text like '%9999-0000%'), 'contato não vaza';
  perform central.moderar_resposta(m, r1, true, 'resposta procede');

  -- denúncia falsa → punição bloqueia novos registros do clã
  perform central.moderar_ocorrencia(m, o2, 'marcar_falsa', 'print montado', 10);
  function_falhou := false;
  begin perform central.registrar_ocorrencia(c2, 'u2', '99990004', 'Outro', 'golpe', 'outro golpe aqui', array['y.png']);
  exception when others then function_falhou := sqlerrm = 'cla_punido'; end;
  assert function_falhou, 'clã punido não registra';
  j := central.consultar_blacklist('99990003');
  assert (j->>'total')::int = 1 and (j->>'clas_distintos')::int = 1, 'falsa sai da consulta';

  -- limite semanal (5) por clã
  for i in 1..4 loop
    perform central.registrar_ocorrencia(c3, 'u3', (99991000 + i)::text, 'N', 'outro', 'ocorrência de teste', array['z.png']);
  end loop;
  perform central.registrar_ocorrencia(c3, 'u3', '99991005', 'N', 'outro', 'ocorrência de teste', array['z.png']);
  function_falhou := false;
  begin perform central.registrar_ocorrencia(c3, 'u3', '99991006', 'N', 'outro', 'ocorrência de teste', array['z.png']);
  exception when others then function_falhou := sqlerrm = 'limite_semanal'; end;
  assert function_falhou, 'limite semanal';

  -- expiração por data: ativa vencida sai da contagem
  insert into central.ocorrencias(id_oxide, nick_na_epoca, cla_autor, tipo, descricao, provas, expira_em)
  values ('99990005', 'Velho', c1, 'golpe', 'golpe antigo de teste', array['v.png'], now() - interval '1 minute');
  j := central.consultar_blacklist('99990005');
  assert (j->>'total')::int = 0 and (j->>'expiradas')::int = 1, 'vencida conta como expirada';

  -- nada se apaga: gatilhos de bloqueio presentes (DELETE/TRUNCATE em todas; UPDATE em moderacao/punicoes)
  assert (select count(*) from pg_trigger t join pg_class c on c.oid = t.tgrelid
           join pg_namespace n on n.oid = c.relnamespace
          where n.nspname = 'central' and t.tgname like '%\_sem\_%') = 18, 'gatilhos nada-se-apaga';

  -- limite de validações por clã (15/dia; acertos de cache não contam)
  assert central.cla_pode_validar(c1), 'pode validar';
  insert into central.chamadas(cla_id, rota, id_oxide, resultado)
  select c1, 'validar-id', '1234', 'valido' from generate_series(1, central.cfg_int('validacoes_por_cla_dia', 15));
  assert not central.cla_pode_validar(c1), 'limite por clã';
  insert into central.chamadas(cla_id, rota, id_oxide, resultado) values (c2, 'validar-id', '1234', 'cache:valido');
  assert central.cla_pode_validar(c2), 'cache não conta no limite';

  raise notice 'C001 smoke OK';
end $$;
select 'C001 smoke OK' as resultado;
rollback;
