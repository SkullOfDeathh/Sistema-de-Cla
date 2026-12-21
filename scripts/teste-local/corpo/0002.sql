-- ===== 0002 RECURSOS =====
reset role;
select public.semear_recursos_padrao((select a from t_cla));
select public.semear_recursos_padrao((select a from t_cla)); -- idempotente
set local role authenticated;
select pg_temp.como('aaaaaaaa-0000-0000-0000-000000000003');
select pg_temp.checa((select count(*) from public.recursos) = 5, 'membro vê os 5 recursos padrão');
select pg_temp.checa((select array_agg(chave order by ordem) from public.recursos) = array['madeira','pedra','metal','sulfur','gasolina'], 'chaves padrão');
select pg_temp.espera_erro($$select public.salvar_recurso(null,'Carvão','🪨',true)$$, 'sem permissão');
select pg_temp.espera_erro($$insert into public.recursos(cla_id,chave,nome) values ((select a from t_cla),'x','X')$$, 'permission denied');
select pg_temp.espera_erro($$delete from public.recursos$$, 'permission denied');
-- seguidor e outro clã não veem
select pg_temp.como('aaaaaaaa-0000-0000-0000-000000000004');
select pg_temp.checa((select count(*) from public.recursos) = 0, 'seguidor não vê recursos');
select pg_temp.como('bbbbbbbb-0000-0000-0000-000000000001');
select pg_temp.checa((select count(*) from public.recursos) = 0, 'B não vê recursos de A');
-- vice (farm_metas) cria, edita, desativa
select pg_temp.como('aaaaaaaa-0000-0000-0000-000000000005');
insert into t_ids select 'carvao', public.salvar_recurso(null, 'Carvão', '⚫', true);
select pg_temp.checa((select chave from public.recursos where id = (select v from t_ids where k='carvao')) = 'carvao', 'chave gerada do nome');
select public.salvar_recurso((select v from t_ids where k='carvao'), 'Carvão vegetal', null, false);
select pg_temp.checa((select not ativo and nome = 'Carvão vegetal' and icone = '⚫' from public.recursos where id = (select v from t_ids where k='carvao')), 'editou e desativou, ícone mantido');
select pg_temp.espera_erro($$select public.salvar_recurso(null,'Madeira',null,true)$$, 'já existe');
select pg_temp.espera_erro($$select public.salvar_recurso(null,'  ',null,true)$$, 'nome');
select pg_temp.checa(exists (select 1 from public.eventos where tabela = 'recursos' and acao = 'criar'), 'evento registrado');
-- B não edita recurso de A
select pg_temp.como('bbbbbbbb-0000-0000-0000-000000000001');
select pg_temp.espera_erro(format($$select public.salvar_recurso(%L,'Hack',null,true)$$, (select v from t_ids where k='carvao')), 'não encontrado');
-- internas fechadas
select pg_temp.espera_erro($$select public.semear_recursos_padrao(gen_random_uuid())$$, 'permission denied');
select pg_temp.checa(public.hoje_br() is not null and public.inicio_semana(date '2026-12-24') = date '2026-12-21', 'semana começa na segunda');
reset role;
select pg_temp.checa(pg_temp.fk_sem_indice(array['recursos']) is null, 'FK sem índice em recursos');
