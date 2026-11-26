-- Extração para o Staging, fase 1 (sem parâmetros). Colunas explícitas, sem identificadores diretos (ADR 0009).
-- Superconjunto bruto: as regras rodam no PySpark (ADR 0008). Ver docs/especificacao-etl.md.
-- Auditoria do cadastro (endereço na Data de referência), só dos cidadãos ativos desses grupos e só as colunas de endereço.
select t.co_seq_tacidadao, t.co_seq_cidadao, t.co_tipo_auditoria, t.dt_auditoria,
       t.no_bairro, t.ds_cep, t.co_localidade_endereco
  from ta_cidadao t
 where t.co_seq_cidadao in (select c.co_seq_cidadao from tb_cidadao c
                             where c.st_ativo = 1 and c.co_seq_cidadao in (select pr.co_cidadao from tb_prontuario pr where pr.co_prontuario_grupo in (select x.co_prontuario_grupo from tb_pre_natal pn join tb_prontuario x on x.co_seq_prontuario = pn.co_prontuario)))
 order by t.co_seq_tacidadao
