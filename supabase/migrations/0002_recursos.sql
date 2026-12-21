-- ============================================================
-- 0002 — FARM: RECURSOS DO CLÃ + utilitários de data
-- Cada clã tem a sua lista de recursos (madeira, sulfur...). Metas e entregas apontam para cá.
-- Nada se apaga: recurso sai de uso com ativo=false.
-- ============================================================

-- ---------- utilitários de data (fuso do jogo/clã: America/Sao_Paulo; semana começa na segunda) ----------
create or replace function public.hoje_br() returns date
language sql stable set search_path = public as $$
  select (now() at time zone 'America/Sao_Paulo')::date
$$;

create or replace function public.inicio_semana(p_data date) returns date
language sql immutable set search_path = public as $$
  select (date_trunc('week', p_data::timestamp))::date
$$;

-- chave estável a partir do nome ("Carvão vegetal" → "carvao_vegetal")
create or replace function public.chave_de_nome(p_nome text) returns text
language sql immutable set search_path = public as $$
  select left(trim(both '_' from regexp_replace(
           translate(lower(trim(p_nome)), 'áàâãäéèêëíìîïóòôõöúùûüç', 'aaaaaeeeeiiiiooooouuuuc'),
           '[^a-z0-9]+', '_', 'g')), 30)
$$;

-- ---------- RECURSOS ----------
create table public.recursos (
  id         uuid primary key default gen_random_uuid(),
  cla_id     uuid not null references public.clas(id),
  chave      text not null check (chave ~ '^[a-z0-9_]{1,30}$'),
  nome       text not null check (length(trim(nome)) between 1 and 30),
  icone      text,                      -- emoji ou caminho em web/temas/<slug>/ (ex.: "icone-madeira.png")
  ativo      boolean not null default true,
  ordem      int not null default 0,
  criado_em  timestamptz not null default now(),
  unique (cla_id, chave)
);
create index recursos_cla on public.recursos(cla_id, ativo, ordem);

alter table public.recursos enable row level security;
create policy recursos_ler on public.recursos for select to authenticated
  using (cla_id = (select public.meu_cla()) and (select public.sou_membro()));
revoke all on public.recursos from anon;
revoke insert, update, delete, truncate on public.recursos from authenticated;
grant select on public.recursos to authenticated;

-- ---------- RPC: criar/editar recurso (farm_metas) ----------
-- p_id null = cria. Campos null na edição = mantém.
create or replace function public.salvar_recurso(p_id uuid, p_nome text, p_icone text default null, p_ativo boolean default null)
returns uuid language plpgsql security definer set search_path = public as $$
declare v public.recursos; v_chave text; v_id uuid;
begin
  if not public.tem_permissao('farm_metas') then raise exception 'sem permissão (farm_metas)'; end if;
  if p_nome is not null and length(trim(p_nome)) = 0 then raise exception 'nome do recurso vazio'; end if;
  if p_id is null then
    if p_nome is null then raise exception 'nome do recurso vazio'; end if;
    v_chave := public.chave_de_nome(p_nome);
    if v_chave = '' then raise exception 'nome do recurso inválido'; end if;
    if exists (select 1 from public.recursos where cla_id = public.meu_cla()
                and (chave = v_chave or lower(nome) = lower(trim(p_nome)))) then
      raise exception 'recurso já existe';
    end if;
    insert into public.recursos(cla_id, chave, nome, icone, ativo, ordem)
    values (public.meu_cla(), v_chave, left(trim(p_nome),30), p_icone, coalesce(p_ativo, true),
            coalesce((select max(ordem) + 1 from public.recursos where cla_id = public.meu_cla()), 1))
    returning id into v_id;
    perform public.registrar_evento('recursos', v_id::text, 'criar',
      jsonb_build_object('nome', p_nome, 'icone', p_icone, 'ativo', coalesce(p_ativo, true)));
    return v_id;
  end if;
  select * into v from public.recursos where id = p_id and cla_id = public.meu_cla() for update;
  if v.id is null then raise exception 'recurso não encontrado'; end if;
  if p_nome is not null and exists (select 1 from public.recursos where cla_id = v.cla_id and id <> v.id
                                     and lower(nome) = lower(trim(p_nome))) then
    raise exception 'recurso já existe';
  end if;
  update public.recursos set nome = coalesce(left(trim(p_nome),30), nome), icone = coalesce(p_icone, icone),
         ativo = coalesce(p_ativo, ativo) where id = v.id;
  perform public.registrar_evento('recursos', v.id::text, 'editar',
    jsonb_build_object('antes', jsonb_build_object('nome', v.nome, 'icone', v.icone, 'ativo', v.ativo),
                       'depois', jsonb_strip_nulls(jsonb_build_object('nome', p_nome, 'icone', p_icone, 'ativo', p_ativo))));
  return v.id;
end $$;

-- ---------- interna: recursos padrão do Oxide (bootstrap de clã; idempotente) ----------
create or replace function public.semear_recursos_padrao(p_cla uuid)
returns void language sql security definer set search_path = public as $$
  insert into public.recursos(cla_id, chave, nome, icone, ordem)
  select p_cla, r.chave, r.nome, r.icone, r.ordem from (values
    ('madeira','Madeira','🪵',1), ('pedra','Pedra','🪨',2), ('metal','Metal','⚙️',3),
    ('sulfur','Sulfur','🧪',4), ('gasolina','Gasolina','⛽',5)) r(chave,nome,icone,ordem)
  on conflict (cla_id, chave) do nothing
$$;

-- ---------- EXECUÇÃO (grant por função) ----------
revoke execute on function public.hoje_br(), public.inicio_semana(date), public.chave_de_nome(text),
  public.salvar_recurso(uuid,text,text,boolean), public.semear_recursos_padrao(uuid) from public, anon;
grant execute on function public.hoje_br(), public.inicio_semana(date), public.chave_de_nome(text),
  public.salvar_recurso(uuid,text,text,boolean) to authenticated;
revoke execute on function public.semear_recursos_padrao(uuid) from authenticated;
