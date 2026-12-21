-- ============================================================
-- 0019 — MÓDULO ALTS
-- Conta secundária (membros.alt_de) vinculada à ficha principal.
-- Regras (garantidas também por trigger, valendo para editar_ficha):
--   alt ≠ principal; mesmo clã; principal não pode ser alt; alt não pode ter alts;
--   líder supremo não vira alt.
-- ============================================================

create or replace function public.membros_alt_valida()
returns trigger language plpgsql set search_path = public as $$
declare v_pri public.membros;
begin
  if new.alt_de is null then return new; end if;
  if tg_op = 'UPDATE' then
    if new.alt_de is not distinct from old.alt_de then return new; end if;
  end if;
  if new.alt_de = new.id then raise exception 'conta não pode ser alt de si mesma'; end if;
  if new.lider_supremo then raise exception 'líder supremo não pode ser alt'; end if;
  select * into v_pri from public.membros where id = new.alt_de;
  if v_pri.id is null or v_pri.cla_id <> new.cla_id then raise exception 'principal não é do mesmo clã'; end if;
  if v_pri.alt_de is not null then raise exception 'principal escolhido já é alt de outra conta'; end if;
  if exists (select 1 from public.membros where alt_de = new.id) then
    raise exception 'esta conta tem alts vinculadas: uma alt não pode ter alt';
  end if;
  return new;
end $$;

create index if not exists membros_alt_de on public.membros(alt_de) where alt_de is not null;

drop trigger if exists membros_alt_valida on public.membros;
create trigger membros_alt_valida before insert or update of alt_de on public.membros
  for each row execute function public.membros_alt_valida();

-- ============================================================
-- RPCs
-- ============================================================
create or replace function public.vincular_alt(p_alt uuid, p_principal uuid)
returns void language plpgsql security definer set search_path = public as $$
declare v_cla uuid := public.exigir_modulo('alts','membros_gerenciar'); v public.membros;
begin
  select * into v from public.membros where id = p_alt and cla_id = v_cla for update;
  if v.id is null then raise exception 'ficha da alt não encontrada'; end if;
  if v.alt_de is not null then raise exception 'conta já é alt: desvincule antes'; end if;
  if not public.membro_do_cla(p_principal, v_cla) then raise exception 'principal não é membro do clã'; end if;
  update public.membros set alt_de = p_principal where id = v.id;   -- trigger valida as regras
  perform public.registrar_evento('membros', v.id::text, 'vincular_alt', jsonb_build_object('principal',p_principal));
end $$;

create or replace function public.desvincular_alt(p_alt uuid, p_motivo text)
returns void language plpgsql security definer set search_path = public as $$
declare v_cla uuid := public.exigir_modulo('alts','membros_gerenciar'); v public.membros;
begin
  if coalesce(btrim(p_motivo),'') = '' then raise exception 'informe o motivo'; end if;
  select * into v from public.membros where id = p_alt and cla_id = v_cla for update;
  if v.id is null or v.alt_de is null then raise exception 'conta não é alt'; end if;
  update public.membros set alt_de = null where id = v.id;
  perform public.registrar_evento('membros', v.id::text, 'desvincular_alt',
    jsonb_build_object('principal_antes',v.alt_de,'motivo',p_motivo));
end $$;

-- ---------- EXECUÇÃO ----------
revoke execute on all functions in schema public from public, anon;
grant execute on function
  public.vincular_alt(uuid,uuid),
  public.desvincular_alt(uuid,text)
to authenticated;
revoke execute on function public.membros_alt_valida() from authenticated;
do $$ begin
  if to_regprocedure('public.candidatar(text,text,text,text,text,uuid)') is not null then
    grant execute on function public.candidatar(text,text,text,text,text,uuid) to anon; end if;
  if to_regprocedure('public.vagas_abertas(text)') is not null then
    grant execute on function public.vagas_abertas(text) to anon; end if;
end $$;
