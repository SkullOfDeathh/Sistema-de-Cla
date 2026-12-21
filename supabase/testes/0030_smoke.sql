-- Smoke 0030 (projeto do clã). Transação com rollback. Saída esperada: linha '0030 smoke OK'.
begin;
do $$
declare v_cla uuid; v_user uuid := gen_random_uuid(); n int; falhou boolean;
begin
  -- anon/authenticated não executam as funções internas da integração
  assert not has_function_privilege('anon', 'public.registrar_evento_central(uuid,text,text,jsonb)', 'execute');
  assert not has_function_privilege('authenticated', 'public.registrar_evento_central(uuid,text,text,jsonb)', 'execute');
  assert not has_function_privilege('authenticated', 'public.gravar_validacao_promocao(uuid,text,jsonb)', 'execute');
  assert has_function_privilege('service_role', 'public.registrar_evento_central(uuid,text,text,jsonb)', 'execute');

  -- grava evento no clã do usuário
  v_cla := public.criar_cla('smoke-0030', 'Smoke 0030', 'S30', '{}');
  insert into auth.users(id, email) values (v_user, 'smoke0030@exemplo.invalid');
  insert into public.perfis(user_id, cla_id) values (v_user, v_cla);
  perform public.registrar_evento_central(v_user, 'blacklist_consultar', '12345678', '{"status":200}');
  select count(*) into n from public.eventos where cla_id = v_cla and tabela = 'central' and ator = v_user;
  assert n = 1, 'evento gravado no clã certo';

  -- ação fora da lista é recusada
  falhou := false;
  begin perform public.registrar_evento_central(v_user, 'apagar_tudo', null, null);
  exception when others then falhou := true; end;
  assert falhou, 'ação inválida recusada';
end $$;
select '0030 smoke OK' as resultado;
rollback;
