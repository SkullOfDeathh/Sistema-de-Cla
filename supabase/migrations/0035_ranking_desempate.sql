-- Ranking geral: quem mais entregou (soma de todos os recursos aprovados no período).
-- Empate na soma: fica na frente quem chegou primeiro a esse total, ou seja,
-- quem enviou antes a última entrega aprovada que conta no período.
-- Posições passam a ser únicas (1, 2, 3...), sem posição repetida.
create or replace function public.ranking(p_periodo text, p_ref date default null)
returns table(posicao int, membro_id uuid, nick text, grupo text, total bigint, itens jsonb)
language plpgsql stable security definer set search_path = public as $$
declare v_ref date := coalesce(p_ref, public.hoje_br()); v_de date; v_ate date; v_cla uuid := public.meu_cla();
begin
  if not public.sou_membro() then raise exception 'sem acesso: só membros do clã'; end if;
  if p_periodo = 'dia' then v_de := v_ref; v_ate := v_ref;
  elsif p_periodo = 'semana' then v_de := public.inicio_semana(v_ref); v_ate := v_de + 6;
  else raise exception 'período inválido (dia ou semana)'; end if;
  return query
  with somas as (
    select m.id, m.nick, m.grupo, sum(s.qtd)::bigint total,
           jsonb_agg(jsonb_build_object('recurso_id', r.id, 'recurso', r.nome, 'icone', r.icone, 'qtd', s.qtd) order by r.ordem) itens
      from public.somas_aprovadas(v_cla, v_de, v_ate) s
      join public.membros m on m.id = s.membro_id
      join public.recursos r on r.id = s.recurso_id
     group by m.id, m.nick, m.grupo
  ), chegou as (
    select e.membro_id, max(e.criado_em) quando
      from public.entregas e
     where e.cla_id = v_cla and e.status = 'aprovado' and e.data between v_de and v_ate
     group by e.membro_id
  )
  select (row_number() over (order by s.total desc, c.quando asc nulls last, s.nick))::int,
         s.id, s.nick, s.grupo, s.total, s.itens
    from somas s left join chegou c on c.membro_id = s.id
   order by 1;
end $$;
