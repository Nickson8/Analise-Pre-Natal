-- Extração para o Staging, fase 2. Parâmetro fat_cidadaos: array bigint com os co_seq_fat_cidadao_pec de
-- 05-fat-cidadao-pec, calculado a partir do Staging da fase 1 (sem o CTE do universo na VM).
-- Junta pelo unnest (hash join sobre leitura sequencial); `= any(array)` leva a busca aleatória no heap e estoura
-- o statement_timeout. Superconjunto bruto desde 2021-01-01 (co_dim_tempo = aaaammdd). Colunas explícitas (ADR 0008, ADR 0009).
-- Ficha de Procedimentos, procedimentos (testes rápidos de G/H).
select f.co_seq_fat_proced_atend_proced, f.co_fat_procedimento, f.co_fat_cidadao_pec, f.co_dim_tempo, f.co_dim_cbo,
       f.co_dim_equipe, f.co_dim_unidade_saude, f.co_dim_procedimento
  from unnest(%(fat_cidadaos)s::bigint[]) as u(id)
  join tb_fat_proced_atend_proced f on f.co_fat_cidadao_pec = u.id
 where f.co_dim_tempo >= 20210101
 order by f.co_seq_fat_proced_atend_proced
