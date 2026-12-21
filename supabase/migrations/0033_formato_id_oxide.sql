-- 0033 — O ID do Oxide não é só número: formato tipo 02-LJ1-GR4.
-- Aceita letras e números em blocos separados por hífen; grava sempre em MAIÚSCULAS e sem espaços.
create or replace function public.normalizar_id_oxide() returns trigger
language plpgsql set search_path = public as $$
begin
  new.id_oxide := upper(regexp_replace(coalesce(new.id_oxide,''), '\s+', '', 'g'));
  return new;
end $$;
revoke execute on function public.normalizar_id_oxide() from public, anon, authenticated;

alter table public.membros          drop constraint if exists membros_id_oxide_check;
alter table public.pedidos_promocao drop constraint if exists pedidos_promocao_id_oxide_check;
alter table public.candidaturas     drop constraint if exists candidaturas_id_oxide_check;

alter table public.membros          add constraint membros_id_oxide_check          check (id_oxide ~ '^[0-9A-Z]{1,8}(-[0-9A-Z]{1,8}){0,5}$' and char_length(id_oxide) between 4 and 30);
alter table public.pedidos_promocao add constraint pedidos_promocao_id_oxide_check check (id_oxide ~ '^[0-9A-Z]{1,8}(-[0-9A-Z]{1,8}){0,5}$' and char_length(id_oxide) between 4 and 30);
alter table public.candidaturas     add constraint candidaturas_id_oxide_check     check (id_oxide ~ '^[0-9A-Z]{1,8}(-[0-9A-Z]{1,8}){0,5}$' and char_length(id_oxide) between 4 and 30);

create trigger membros_norm_id          before insert or update of id_oxide on public.membros          for each row execute function public.normalizar_id_oxide();
create trigger pedidos_promocao_norm_id before insert or update of id_oxide on public.pedidos_promocao for each row execute function public.normalizar_id_oxide();
create trigger candidaturas_norm_id     before insert or update of id_oxide on public.candidaturas     for each row execute function public.normalizar_id_oxide();
