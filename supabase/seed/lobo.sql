-- ============================================================
-- SEED DO PILOTO — Clã Lobo (projeto povnptjxzuaprnuklyhb). Rodar como postgres/service role, depois de 0001–0009.
-- Idempotente. NÃO cria usuários: o dono entra pelo site e depois roda
--   select public.tornar_lider_supremo('<user_id do dono>', '<ID no Oxide>', '<nick>');
-- (Até 21/12/2026 este piloto era o Clã Dead; o registro foi renomeado para 'lobo'.)
-- ============================================================
do $$
declare v_cla uuid;
begin
  select id into v_cla from public.clas where slug = 'lobo';
  if v_cla is null then
    v_cla := public.criar_cla('lobo', 'Clã Lobo', 'LOBO',
      '{"fundo":"#070b14","superficie":"#0f1626","texto":"#e8eef8","destaque":"#1e6fd9","nome_curto":"Clã Lobo","logo":"logo.png"}'::jsonb);
  end if;
  perform public.semear_recursos_padrao(v_cla);
  update public.recursos set icone = 'icone-madeira.png'  where cla_id = v_cla and chave = 'madeira';
  update public.recursos set icone = 'icone-sulfur.png'   where cla_id = v_cla and chave = 'sulfur';
  update public.recursos set icone = 'icone-gasolina.png' where cla_id = v_cla and chave = 'gasolina';
end $$;

select c.slug, c.nome, c.config->>'meta_periodo' as meta_periodo,
       (select count(*) from public.patentes p where p.cla_id = c.id) as patentes
  from public.clas c where c.slug = 'lobo';
