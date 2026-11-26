-- Extração para o Staging, fase 1 (sem parâmetros). Colunas explícitas, sem identificadores diretos (ADR 0009).
-- Superconjunto bruto: as regras rodam no PySpark (ADR 0008). Ver docs/especificacao-etl.md.
-- Problemas/condições dos prontuários desses grupos (código de aborto do desfecho). Sem ds_outro (texto livre).
select p.co_seq_problema, p.co_unico_problema, p.co_prontuario, p.co_ciap, p.co_cid10
  from tb_problema p
 where p.co_prontuario in (select pr.co_seq_prontuario from tb_prontuario pr where pr.co_prontuario_grupo in (select x.co_prontuario_grupo from tb_pre_natal pn join tb_prontuario x on x.co_seq_prontuario = pn.co_prontuario))
 order by p.co_seq_problema
