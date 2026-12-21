-- ===== 0009 STORAGE: BUCKET "prints" =====
-- Precisa do schema storage (Supabase). No Postgres local de teste há um stub mínimo (buckets/objects/foldername).
reset role;
select pg_temp.checa((select not public and file_size_limit = 5242880 and allowed_mime_types = array['image/*']
  from storage.buckets where id = 'prints'), 'bucket prints privado, 5MB, só imagem');
create temp table t_p as select (select a from t_cla)::text pa, (select b from t_cla)::text pb;
grant select on t_p to authenticated;
set local role authenticated;
-- seguidor sobe print na própria pasta (pedido de entrada), não na de outro nem em outro clã
select pg_temp.como('aaaaaaaa-0000-0000-0000-000000000004');
insert into storage.objects(bucket_id, name, owner) values ('prints', (select pa from t_p) || '/aaaaaaaa-0000-0000-0000-000000000004/perfil.png', auth.uid());
select pg_temp.espera_erro($$insert into storage.objects(bucket_id, name) values ('prints', (select pa from t_p) || '/aaaaaaaa-0000-0000-0000-000000000003/x.png')$$, 'row-level security');
select pg_temp.espera_erro($$insert into storage.objects(bucket_id, name) values ('prints', (select pb from t_p) || '/aaaaaaaa-0000-0000-0000-000000000004/x.png')$$, 'row-level security');
select pg_temp.espera_erro($$insert into storage.objects(bucket_id, name) values ('prints', 'solto.png')$$, 'row-level security');
-- membro sobe o próprio; vê só os próprios
select pg_temp.como('aaaaaaaa-0000-0000-0000-000000000003');
insert into storage.objects(bucket_id, name, owner) values ('prints', (select pa from t_p) || '/aaaaaaaa-0000-0000-0000-000000000003/e1.jpg', auth.uid());
select pg_temp.checa((select count(*) from storage.objects where bucket_id = 'prints') = 1, 'membro vê só os próprios prints');
-- liderança vê os do clã; B não vê os de A
select pg_temp.como('aaaaaaaa-0000-0000-0000-000000000002');
select pg_temp.checa((select count(*) from storage.objects where bucket_id = 'prints') = 2, 'oficial vê os prints do clã');
select pg_temp.como('bbbbbbbb-0000-0000-0000-000000000001');
select pg_temp.checa((select count(*) from storage.objects where bucket_id = 'prints') = 0, 'B não vê prints de A');
-- ninguém troca nem apaga print (nada se apaga)
select pg_temp.como('aaaaaaaa-0000-0000-0000-000000000003');
update storage.objects set name = name || '.x' where bucket_id = 'prints';
delete from storage.objects where bucket_id = 'prints';
reset role;
select pg_temp.checa((select count(*) from storage.objects where bucket_id = 'prints' and name not like '%.x') = 2, 'update/delete não pegam');
set local role anon;
select pg_temp.como('');
select pg_temp.checa((select count(*) from storage.objects where bucket_id = 'prints') = 0, 'anon não vê prints');
set local role authenticated;
