-- ============================================================
-- SEED DO PILOTO — Clã Dead (projeto dead-piloto). Rodar como postgres/service role, depois de 0001–0009.
-- Idempotente: pode rodar de novo sem duplicar. NÃO cria usuários: o dono entra pelo site e depois roda
--   select public.tornar_lider_supremo('<user_id do dono>', '<ID no Oxide>', '<nick>');
-- ============================================================
do $$
declare v_cla uuid;
begin
  select id into v_cla from public.clas where slug = 'dead';
  if v_cla is null then
    v_cla := public.criar_cla('dead', 'Clã Dead', 'DEAD',
      '{"primaria":"#c1121f","fundo":"#0b0b0d","texto":"#f2f2f2"}'::jsonb);
  end if;

  -- recursos padrão do Oxide (madeira, pedra, metal, sulfur, gasolina)
  perform public.semear_recursos_padrao(v_cla);
  -- ícones do DEAD FARM antigo (arquivos em web/temas/dead/); o Dead farma madeira, sulfur e gasolina
  update public.recursos set icone = 'icone-madeira.png'  where cla_id = v_cla and chave = 'madeira';
  update public.recursos set icone = 'icone-sulfur.png'   where cla_id = v_cla and chave = 'sulfur';
  update public.recursos set icone = 'icone-gasolina.png' where cla_id = v_cla and chave = 'gasolina';
  update public.recursos set ativo = false where cla_id = v_cla and chave in ('pedra','metal');

  -- regra do dono no DEAD FARM v55: "a meta zera todo dia" → meta diária. Metas em si: a liderança define no app.
  update public.clas set config = jsonb_set(config, '{meta_periodo}', '"diaria"') where id = v_cla;
end $$;

select c.slug, c.nome, c.config->>'meta_periodo' as meta_periodo,
       (select count(*) from public.patentes p where p.cla_id = c.id) as patentes,
       (select string_agg(r.nome || case when r.ativo then '' else ' (off)' end, ', ' order by r.ordem)
          from public.recursos r where r.cla_id = c.id) as recursos
  from public.clas c where c.slug = 'dead';
