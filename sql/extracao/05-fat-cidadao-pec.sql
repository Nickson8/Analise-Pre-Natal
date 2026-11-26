-- Extração para o Staging, fase 1 (sem parâmetros). Colunas explícitas, sem identificadores diretos (ADR 0009).
-- Superconjunto bruto: as regras rodam no PySpark (ADR 0008). Ver docs/especificacao-etl.md.
-- Ponte cidadão → fatos. Os ids daqui são o parâmetro fat_cidadaos da fase 2.
select f.co_seq_fat_cidadao_pec, f.co_cidadao
  from tb_fat_cidadao_pec f
 where f.co_cidadao in (select pr.co_cidadao from tb_prontuario pr where pr.co_prontuario_grupo in (select x.co_prontuario_grupo from tb_pre_natal pn join tb_prontuario x on x.co_seq_prontuario = pn.co_prontuario))
 order by f.co_seq_fat_cidadao_pec
