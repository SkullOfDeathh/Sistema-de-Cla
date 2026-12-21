-- ============================================================
-- 0006 — FARM: MEDALHAS E DESTAQUES
-- destaques(): calculado na hora a partir das entregas APROVADAS (não grava nada).
-- medalhas: concedidas pela liderança (farm_metas); nada se apaga — medalha errada vira 'anulada'.
-- ============================================================

create table public.medalhas (
  id               uuid primary key default gen_random_uuid(),
  cla_id           uuid not null references public.clas(id),
  membro_id        uuid not null references public.membros(id),
  tipo             text not null default 'manual'
                     check (tipo in ('manual','destaque_semana','destaque_dia','meta_batida','top_recurso')),
  titulo           text not null check (length(trim(titulo)) between 1 and 40),
  motivo           text check (length(motivo) <= 200),
  ref              date,                                  -- dia/semana a que se refere
  status           text not null default 'ativa' check (status in ('ativa','anulada')),
  concedida_por    uuid references auth.users(id),
  criado_em        timestamptz not null default now(),
  anulada_por      uuid references auth.users(id),
  anulada_em       timestamptz,
  motivo_anulacao  text
);
create index medalhas_cla on public.medalhas(cla_id, status, criado_em desc);
create index medalhas_membro on public.medalhas(membro_id, status);
create index medalhas_concedida_por on public.medalhas(concedida_por);
create index medalhas_anulada_por on public.medalhas(anulada_por) where anulada_por is not null;
-- automática não repete para o mesmo membro/tipo/ref (manual pode repetir)
create unique index medalhas_unica on public.medalhas(membro_id, tipo, ref, titulo) where status = 'ativa' and tipo <> 'manual';

alter table public.medalhas enable row level security;
create policy medalhas_ler on public.medalhas for select to authenticated
  using (cla_id = (select public.meu_cla()) and (select public.sou_membro()));
revoke all on public.medalhas from anon;
revoke insert, update, delete, truncate on public.medalhas from authenticated;
grant select on public.medalhas to authenticated;

-- ---------- RPC: destaques do período (todo membro) ----------
-- categoria: 'top_total' (maior soma), 'top_recurso' (maior de cada recurso), 'meta_batida' (bateu todas as metas > 0
-- do próprio grupo; só quando o período pedido é o período de meta do clã: semana↔semanal, dia↔diaria).
create or replace function public.destaques(p_periodo text default 'semana', p_ref date default null)
returns table(categoria text, recurso_id uuid, recurso text, membro_id uuid, nick text, valor bigint)
language plpgsql stable security definer set search_path = public as $$
declare v_cla uuid := public.meu_cla(); v_ref date := coalesce(p_ref, public.hoje_br()); v_de date; v_ate date; v_per text;
begin
  if not public.sou_membro() then raise exception 'sem acesso: só membros do clã'; end if;
  if p_periodo = 'dia' then v_de := v_ref; v_ate := v_ref;
  elsif p_periodo = 'semana' then v_de := public.inicio_semana(v_ref); v_ate := v_de + 6;
  else raise exception 'período inválido (dia ou semana)'; end if;
  v_per := public.periodo_meta_cla(v_cla);

  return query
  select 'top_total'::text, null::uuid, null::text, t.membro_id, m.nick, t.total
    from (select s.membro_id, sum(s.qtd)::bigint total, rank() over (order by sum(s.qtd) desc) rk
            from public.somas_aprovadas(v_cla, v_de, v_ate) s group by s.membro_id) t
    join public.membros m on m.id = t.membro_id
   where t.rk = 1;

  return query
  select 'top_recurso'::text, r.id, r.nome, t.membro_id, m.nick, t.qtd
    from (select s.*, rank() over (partition by s.recurso_id order by s.qtd desc) rk from public.somas_aprovadas(v_cla, v_de, v_ate) s) t
    join public.membros m on m.id = t.membro_id
    join public.recursos r on r.id = t.recurso_id
   where t.rk = 1
   order by r.ordem;

  if (p_periodo = 'semana' and v_per = 'semanal') or (p_periodo = 'dia' and v_per = 'diaria') then
    return query
    select 'meta_batida'::text, null::uuid, null::text, m.id, m.nick,
           (select coalesce(sum(s.qtd),0)::bigint from public.somas_aprovadas(v_cla, v_de, v_ate) s where s.membro_id = m.id)
      from public.membros m
     where m.cla_id = v_cla and m.status <> 'saiu'
       and exists (select 1 from public.recursos r where r.cla_id = v_cla and r.ativo
                     and public.meta_vigente(v_cla, r.id, m.grupo, v_per, v_ate) > 0)
       and not exists (select 1 from public.recursos r where r.cla_id = v_cla and r.ativo
                         and public.meta_vigente(v_cla, r.id, m.grupo, v_per, v_ate) >
                             coalesce((select s.qtd from public.somas_aprovadas(v_cla, v_de, v_ate) s where s.membro_id = m.id and s.recurso_id = r.id), 0))
     order by m.nick;
  end if;
end $$;

-- ---------- RPC: conceder medalha (farm_metas) ----------
create or replace function public.conceder_medalha(p_membro uuid, p_titulo text, p_motivo text default null,
  p_tipo text default 'manual', p_ref date default null)
returns uuid language plpgsql security definer set search_path = public as $$
declare v_id uuid; v_supremo boolean;
begin
  if not public.tem_permissao('farm_metas') then raise exception 'sem permissão (farm_metas)'; end if;
  if coalesce(trim(p_titulo),'') = '' or length(trim(p_titulo)) > 40 then raise exception 'título inválido (1 a 40 letras)'; end if;
  if p_tipo not in ('manual','destaque_semana','destaque_dia','meta_batida','top_recurso') then raise exception 'tipo inválido'; end if;
  if not exists (select 1 from public.membros where id = p_membro and cla_id = public.meu_cla() and status <> 'saiu') then
    raise exception 'membro não encontrado';
  end if;
  select lider_supremo into v_supremo from public.membros where id = public.meu_membro();
  if p_membro = public.meu_membro() and not coalesce(v_supremo,false) then raise exception 'não pode dar medalha para a própria ficha'; end if;
  if p_tipo <> 'manual' and exists (select 1 from public.medalhas where membro_id = p_membro and tipo = p_tipo
                                     and ref is not distinct from p_ref and titulo = trim(p_titulo) and status = 'ativa') then
    raise exception 'membro já tem essa medalha';
  end if;
  insert into public.medalhas(cla_id, membro_id, tipo, titulo, motivo, ref, concedida_por)
  values (public.meu_cla(), p_membro, p_tipo, trim(p_titulo), left(p_motivo,200), p_ref, auth.uid())
  returning id into v_id;
  perform public.registrar_evento('medalhas', v_id::text, 'conceder',
    jsonb_build_object('membro', p_membro, 'titulo', p_titulo, 'tipo', p_tipo, 'ref', p_ref));
  return v_id;
end $$;

-- ---------- RPC: anular medalha (farm_metas, com motivo) ----------
create or replace function public.anular_medalha(p_medalha uuid, p_motivo text)
returns void language plpgsql security definer set search_path = public as $$
declare v public.medalhas;
begin
  if not public.tem_permissao('farm_metas') then raise exception 'sem permissão (farm_metas)'; end if;
  select * into v from public.medalhas where id = p_medalha and cla_id = public.meu_cla() for update;
  if v.id is null then raise exception 'medalha não encontrada'; end if;
  if coalesce(trim(p_motivo),'') = '' then raise exception 'escreve o motivo'; end if;
  if v.status = 'anulada' then raise exception 'medalha já anulada'; end if;
  update public.medalhas set status = 'anulada', anulada_por = auth.uid(), anulada_em = now(), motivo_anulacao = p_motivo
   where id = v.id;
  perform public.registrar_evento('medalhas', v.id::text, 'anular', jsonb_build_object('motivo', p_motivo));
end $$;

-- ---------- EXECUÇÃO ----------
revoke execute on function public.destaques(text,date), public.conceder_medalha(uuid,text,text,text,date),
  public.anular_medalha(uuid,text) from public, anon, authenticated;
grant execute on function public.destaques(text,date), public.conceder_medalha(uuid,text,text,text,date),
  public.anular_medalha(uuid,text) to authenticated;
