-- ============================================================
-- 0009 — STORAGE: bucket privado "prints"
-- Caminho do objeto: <cla_id>/<user_id>/<arquivo>  (no front: storage.from('prints').upload(`${cla}/${uid}/${nome}`))
-- Limite 5 MB, só image/*. Cada um sobe só na própria pasta do próprio clã (seguidor também, para o
-- pedido de entrada). Lê: o dono do arquivo, e a liderança do mesmo clã que aprova algo com print.
-- Sem UPDATE/DELETE para clientes (nada se apaga; print novo = arquivo novo).
-- Requer o schema storage do Supabase (no teste local há um stub).
-- ============================================================

insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('prints', 'prints', false, 5242880, array['image/*'])
on conflict (id) do update set public = false, file_size_limit = 5242880, allowed_mime_types = array['image/*'];

-- quem pode ver os prints dos outros no próprio clã
create or replace function public.pode_ver_prints_do_cla() returns boolean
language sql stable security definer set search_path = public as $$
  select public.sou_membro() and (
         public.tem_permissao('aprovacoes_membros') or public.tem_permissao('farm_aprovar_entregas')
      or public.tem_permissao('relatorios_ver') or public.tem_permissao('cofre_aprovar')
      or public.tem_permissao('cofre_conferir') or public.tem_permissao('loot_aprovar')
      or public.tem_permissao('upkeep_gerenciar') or public.tem_permissao('defesa_gerenciar')
      or public.tem_permissao('battle_gerenciar'))
$$;
revoke execute on function public.pode_ver_prints_do_cla() from public, anon;
grant execute on function public.pode_ver_prints_do_cla() to authenticated;

drop policy if exists prints_enviar on storage.objects;
create policy prints_enviar on storage.objects for insert to authenticated
  with check (bucket_id = 'prints'
              and (storage.foldername(name))[1] = (select public.meu_cla())::text
              and (storage.foldername(name))[2] = (select auth.uid())::text
              and array_length(storage.foldername(name), 1) = 2);

drop policy if exists prints_ler on storage.objects;
create policy prints_ler on storage.objects for select to authenticated
  using (bucket_id = 'prints'
         and (storage.foldername(name))[1] = (select public.meu_cla())::text
         and ((storage.foldername(name))[2] = (select auth.uid())::text
              or (select public.pode_ver_prints_do_cla())));
