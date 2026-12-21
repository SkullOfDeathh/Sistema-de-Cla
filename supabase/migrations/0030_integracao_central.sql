-- ============================================================
-- 0030 — INTEGRAÇÃO COM A CENTRAL (lado clã)
-- As edge functions `promocao-validar` e `blacklist` checam permissão com o JWT do usuário
-- (tem_permissao / RLS) e depois gravam com service role. Como service role não tem auth.uid(),
-- o log de eventos precisa de uma variante interna que recebe o usuário explicitamente.
-- Nada aqui é executável por anon/authenticated.
-- ============================================================

-- Log de ações do clã na central (quem consultou/registrou/respondeu/validou), no clã do próprio usuário.
create or replace function public.registrar_evento_central(p_user uuid, p_acao text, p_registro text, p_dados jsonb)
returns void language plpgsql security definer set search_path = public as $$
declare v_cla uuid;
begin
  if p_acao not in ('validar_promocao','blacklist_consultar','blacklist_registrar','blacklist_responder',
                    'blacklist_upload','blacklist_provas') then
    raise exception 'ação inválida';
  end if;
  select cla_id into v_cla from public.perfis where user_id = p_user;
  if v_cla is null then raise exception 'usuário sem perfil'; end if;
  insert into public.eventos(cla_id, tabela, registro_id, acao, ator, dados)
  values (v_cla, 'central', p_registro, p_acao, p_user, p_dados);
end $$;

revoke execute on function public.registrar_evento_central(uuid,text,text,jsonb) from public, anon, authenticated;
grant execute on function public.registrar_evento_central(uuid,text,text,jsonb) to service_role;
grant execute on function public.gravar_validacao_promocao(uuid,text,jsonb) to service_role;

-- Sem o "grant execute on all functions ... to authenticated" da convenção: esta migration não cria
-- função exposta, e o grant em massa aqui (depois de 0002–0029) re-exporia funções internas de outros
-- módulos. Só garante que as internas da integração continuam fechadas.
revoke execute on function public.gravar_validacao_promocao(uuid,text,jsonb) from public, anon, authenticated;
revoke execute on function public.registrar_evento(text,text,text,jsonb) from public, anon, authenticated;
