-- 0032 — Completar perfil no primeiro acesso (qualquer forma de login).
-- Pede: como te chamam (obrigatório), nick no jogo (obrigatório), contato (opcional).
-- Regra 1 continua: nada aqui consulta ID no Oxide nem blacklist.
alter table public.perfis
  add column if not exists nick_jogo   text check (char_length(nick_jogo) between 2 and 40),
  add column if not exists contato     text check (char_length(contato) <= 60),
  add column if not exists completo_em timestamptz;

create or replace function public.completar_perfil(p_nome text, p_nick text, p_contato text default null)
returns void language plpgsql security definer set search_path = public as $$
begin
  if auth.uid() is null then raise exception 'login necessário'; end if;
  if char_length(trim(coalesce(p_nome,''))) < 2 then raise exception 'digita como te chamam'; end if;
  if char_length(trim(coalesce(p_nick,''))) < 2 then raise exception 'digita seu nick no jogo'; end if;
  update public.perfis
     set display_name = left(trim(p_nome), 40),
         nick_jogo    = left(trim(p_nick), 40),
         contato      = nullif(left(trim(coalesce(p_contato,'')), 60), ''),
         completo_em  = coalesce(completo_em, now())
   where user_id = auth.uid();
  if not found then raise exception 'sem perfil'; end if;
  perform public.registrar_evento('perfis', auth.uid()::text, 'completar', null);
end $$;

revoke execute on function public.completar_perfil(text,text,text) from public, anon;
grant execute on function public.completar_perfil(text,text,text) to authenticated;
