-- ============================================================
-- 0004 — FARM: ENTREGAS
-- Membro registra a própria entrega (itens jsonb [{recurso_id, qtd}] + print opcional).
-- Liderança (farm_aprovar_entregas) aprova/recusa. Só entregas APROVADAS contam para meta/ranking/status.
-- Nada se apaga: correção = registro novo com corrige_id; a antiga vira 'anulado'.
-- print_hash = SHA-256 (hex) do arquivo; repetido no clã → print_repetido=true (só sinaliza).
-- Print em storage: prints/<cla_id>/<user_id>/arquivo (ver 0009).
-- ============================================================

create table public.entregas (
  id              uuid primary key default gen_random_uuid(),
  cla_id          uuid not null references public.clas(id),
  membro_id       uuid not null references public.membros(id),        -- ficha de quem entregou
  registrado_por  uuid references auth.users(id),                     -- conta que lançou
  recebido_por    uuid references public.membros(id),                 -- quem recebeu no jogo (opcional)
  data            date not null default public.hoje_br(),             -- dia da entrega (fuso BR)
  itens           jsonb not null,                                     -- [{"recurso_id": uuid, "qtd": int}]
  print_path      text,
  print_hash      text check (print_hash ~ '^[0-9a-f]{64}$'),
  print_repetido  boolean not null default false,
  ocr             jsonb,                                              -- o que o OCR leu (só pré-preenche)
  status          text not null default 'pendente'
                    check (status in ('pendente','aprovado','recusado','anulado')),
  decidido_por    uuid references auth.users(id),
  decidido_em     timestamptz,
  motivo          text,
  corrige_id      uuid references public.entregas(id),
  anulado_por     uuid references auth.users(id),
  anulado_em      timestamptz,
  criado_em       timestamptz not null default clock_timestamp(),
  check (jsonb_typeof(itens) = 'array' and jsonb_array_length(itens) between 1 and 30)
);
create index entregas_cla_status   on public.entregas(cla_id, status, criado_em desc);
create index entregas_cla_data     on public.entregas(cla_id, data) where status = 'aprovado';
create index entregas_membro       on public.entregas(membro_id, data);
create index entregas_hash         on public.entregas(cla_id, print_hash) where print_hash is not null;
create index entregas_registrado   on public.entregas(registrado_por);
create index entregas_recebido     on public.entregas(recebido_por) where recebido_por is not null;
create index entregas_decidido     on public.entregas(decidido_por) where decidido_por is not null;
create index entregas_anulado      on public.entregas(anulado_por) where anulado_por is not null;
create index entregas_corrige      on public.entregas(corrige_id) where corrige_id is not null;

alter table public.entregas enable row level security;
-- membro vê as próprias; liderança do farm vê todas do clã
create policy entregas_ler on public.entregas for select to authenticated
  using (cla_id = (select public.meu_cla())
         and (membro_id = (select public.meu_membro())
              or (select public.tem_permissao('farm_aprovar_entregas'))
              or (select public.tem_permissao('relatorios_ver'))));
revoke all on public.entregas from anon;
revoke insert, update, delete, truncate on public.entregas from authenticated;
grant select on public.entregas to authenticated;

-- ---------- internas ----------
-- valida e normaliza itens: recurso ativo do clã, qtd inteira > 0, repetidos somados, ordem estável
create or replace function public.normalizar_itens(p_cla uuid, p_itens jsonb)
returns jsonb language plpgsql stable security definer set search_path = public as $$
declare v jsonb; x jsonb; v_rec uuid;
begin
  if p_itens is null or jsonb_typeof(p_itens) <> 'array' or jsonb_array_length(p_itens) = 0 then
    raise exception 'itens inválidos: manda uma lista [{recurso_id, qtd}]';
  end if;
  if jsonb_array_length(p_itens) > 30 then raise exception 'itens demais (máx. 30)'; end if;
  for x in select * from jsonb_array_elements(p_itens) loop
    if jsonb_typeof(x) <> 'object' or jsonb_typeof(x->'qtd') <> 'number'
       or (x->>'qtd')::numeric <> trunc((x->>'qtd')::numeric)
       or (x->>'qtd')::numeric <= 0 or (x->>'qtd')::numeric > 10000000 then
      raise exception 'quantidade inválida (inteiro maior que zero)';
    end if;
    begin v_rec := (x->>'recurso_id')::uuid;
    exception when others then raise exception 'recurso inválido'; end;
    if not exists (select 1 from public.recursos where id = v_rec and cla_id = p_cla and ativo) then
      raise exception 'recurso inválido ou desativado';
    end if;
  end loop;
  select jsonb_agg(jsonb_build_object('recurso_id', r.id, 'qtd', t.qtd) order by r.ordem, r.nome) into v
    from (select (e->>'recurso_id')::uuid rid, sum((e->>'qtd')::int)::int qtd
            from jsonb_array_elements(p_itens) e group by 1) t
    join public.recursos r on r.id = t.rid;
  return v;
end $$;

-- ---------- RPC: registrar a própria entrega ----------
create or replace function public.registrar_entrega(p_itens jsonb, p_print_path text default null,
  p_print_hash text default null, p_ocr jsonb default null, p_recebido_por uuid default null)
returns uuid language plpgsql security definer set search_path = public as $$
declare v_cla uuid := public.meu_cla(); v_eu uuid := public.meu_membro(); v_hash text := lower(p_print_hash);
        v_itens jsonb; v_id uuid; v_rep boolean;
begin
  if v_cla is null or v_eu is null or not public.sou_membro() then raise exception 'sem acesso: só membros do clã'; end if;
  v_itens := public.normalizar_itens(v_cla, p_itens);
  if p_print_path is not null and p_print_path not like v_cla::text || '/' || auth.uid()::text || '/%' then
    raise exception 'print fora da tua pasta (prints/<cla>/<usuário>/...)';
  end if;
  if v_hash is not null and v_hash !~ '^[0-9a-f]{64}$' then raise exception 'print_hash inválido (SHA-256 em hex)'; end if;
  if p_recebido_por is not null and not exists (select 1 from public.membros where id = p_recebido_por and cla_id = v_cla) then
    raise exception 'recebido_por inválido';
  end if;
  v_rep := v_hash is not null and exists (select 1 from public.entregas where cla_id = v_cla and print_hash = v_hash);
  insert into public.entregas(cla_id, membro_id, registrado_por, recebido_por, itens, print_path, print_hash, print_repetido, ocr)
  values (v_cla, v_eu, auth.uid(), p_recebido_por, v_itens, p_print_path, v_hash, v_rep, p_ocr)
  returning id into v_id;
  perform public.registrar_evento('entregas', v_id::text, 'registrar',
    jsonb_build_object('itens', v_itens, 'print_repetido', v_rep));
  return v_id;
end $$;

-- ---------- RPC: aprovar/recusar ----------
-- Quem entregou não decide a própria (exceto o líder supremo). Recusar exige motivo.
create or replace function public.decidir_entrega(p_entrega uuid, p_aprovar boolean, p_motivo text default null)
returns void language plpgsql security definer set search_path = public as $$
declare v public.entregas; v_supremo boolean;
begin
  if not public.tem_permissao('farm_aprovar_entregas') then raise exception 'sem permissão (farm_aprovar_entregas)'; end if;
  select * into v from public.entregas where id = p_entrega and cla_id = public.meu_cla() for update;
  if v.id is null then raise exception 'entrega não encontrada'; end if;
  if v.status <> 'pendente' then raise exception 'entrega não está pendente'; end if;
  select lider_supremo into v_supremo from public.membros where id = public.meu_membro();
  if v.membro_id = public.meu_membro() and not coalesce(v_supremo, false) then
    raise exception 'não pode decidir a própria entrega';
  end if;
  if not p_aprovar and coalesce(trim(p_motivo),'') = '' then raise exception 'para recusar, escreve o motivo'; end if;
  update public.entregas set status = case when p_aprovar then 'aprovado' else 'recusado' end,
         decidido_por = auth.uid(), decidido_em = now(), motivo = p_motivo
   where id = v.id;
  perform public.registrar_evento('entregas', v.id::text, case when p_aprovar then 'aprovar' else 'recusar' end,
    jsonb_build_object('motivo', p_motivo, 'print_repetido', v.print_repetido));
end $$;

-- ---------- RPC: corrigir (gera nova, anula antiga) ----------
-- Autor: só pendente/recusada; a nova volta para 'pendente'.
-- Liderança (farm_aprovar_entregas, não a própria salvo supremo): qualquer não anulada;
-- se a antiga estava aprovada, a nova já nasce aprovada.
create or replace function public.corrigir_entrega(p_entrega uuid, p_itens jsonb, p_motivo text)
returns uuid language plpgsql security definer set search_path = public as $$
declare v public.entregas; v_itens jsonb; v_id uuid; v_lider boolean; v_autor boolean; v_supremo boolean; v_status text;
begin
  if not public.sou_membro() then raise exception 'sem acesso: só membros do clã'; end if;
  if coalesce(trim(p_motivo),'') = '' then raise exception 'escreve o motivo da correção'; end if;
  select * into v from public.entregas where id = p_entrega and cla_id = public.meu_cla() for update;
  if v.id is null then raise exception 'entrega não encontrada'; end if;
  if v.status = 'anulado' then raise exception 'entrega já anulada (corrige a versão nova)'; end if;
  select lider_supremo into v_supremo from public.membros where id = public.meu_membro();
  v_autor := v.membro_id = public.meu_membro();
  v_lider := public.tem_permissao('farm_aprovar_entregas') and (not v_autor or coalesce(v_supremo,false));
  if not v_lider and not (v_autor and v.status in ('pendente','recusado')) then
    raise exception 'sem permissão para corrigir esta entrega';
  end if;
  v_itens := public.normalizar_itens(v.cla_id, p_itens);
  v_status := case when v_lider and v.status = 'aprovado' then 'aprovado' else 'pendente' end;
  update public.entregas set status = 'anulado', anulado_por = auth.uid(), anulado_em = now(),
         motivo = 'corrigida: ' || p_motivo where id = v.id;
  insert into public.entregas(cla_id, membro_id, registrado_por, recebido_por, data, itens, print_path, print_hash,
                              print_repetido, ocr, status, decidido_por, decidido_em, motivo, corrige_id)
  values (v.cla_id, v.membro_id, auth.uid(), v.recebido_por, v.data, v_itens, v.print_path, v.print_hash,
          v.print_repetido, v.ocr, v_status,
          case when v_status = 'aprovado' then auth.uid() end, case when v_status = 'aprovado' then now() end,
          p_motivo, v.id)
  returning id into v_id;
  perform public.registrar_evento('entregas', v_id::text, 'corrigir',
    jsonb_build_object('anulada', v.id, 'antes', v.itens, 'depois', v_itens, 'motivo', p_motivo, 'status', v_status));
  return v_id;
end $$;

-- ---------- RPC: anular (sem substituta) ----------
-- Autor: só a própria pendente. Liderança: qualquer não anulada (não a própria, salvo supremo).
create or replace function public.anular_entrega(p_entrega uuid, p_motivo text)
returns void language plpgsql security definer set search_path = public as $$
declare v public.entregas; v_autor boolean; v_supremo boolean;
begin
  if not public.sou_membro() then raise exception 'sem acesso: só membros do clã'; end if;
  if coalesce(trim(p_motivo),'') = '' then raise exception 'escreve o motivo'; end if;
  select * into v from public.entregas where id = p_entrega and cla_id = public.meu_cla() for update;
  if v.id is null then raise exception 'entrega não encontrada'; end if;
  if v.status = 'anulado' then raise exception 'entrega já anulada'; end if;
  select lider_supremo into v_supremo from public.membros where id = public.meu_membro();
  v_autor := v.membro_id = public.meu_membro();
  if not ((v_autor and v.status = 'pendente')
          or (public.tem_permissao('farm_aprovar_entregas') and (not v_autor or coalesce(v_supremo,false)))) then
    raise exception 'sem permissão para anular esta entrega';
  end if;
  update public.entregas set status = 'anulado', anulado_por = auth.uid(), anulado_em = now(), motivo = p_motivo
   where id = v.id;
  perform public.registrar_evento('entregas', v.id::text, 'anular', jsonb_build_object('motivo', p_motivo, 'status_antes', v.status));
end $$;

-- ---------- EXECUÇÃO ----------
revoke execute on function public.normalizar_itens(uuid,jsonb),
  public.registrar_entrega(jsonb,text,text,jsonb,uuid), public.decidir_entrega(uuid,boolean,text),
  public.corrigir_entrega(uuid,jsonb,text), public.anular_entrega(uuid,text) from public, anon, authenticated;
grant execute on function public.registrar_entrega(jsonb,text,text,jsonb,uuid), public.decidir_entrega(uuid,boolean,text),
  public.corrigir_entrega(uuid,jsonb,text), public.anular_entrega(uuid,text) to authenticated;
