-- Extração para o Staging, fase 1 (sem parâmetros). Colunas explícitas, sem identificadores diretos (ADR 0009).
-- Superconjunto bruto: as regras rodam no PySpark (ADR 0008). Ver docs/especificacao-etl.md.
-- Cidadãos desses grupos: nascimento, escolaridade e endereço atual (bairro, CEP, município). Sem nome, documentos, contato, logradouro.
select c.co_seq_cidadao, c.st_ativo, c.dt_nascimento, c.co_escolaridade,
       c.no_bairro, c.ds_cep, c.co_localidade_endereco
  from tb_cidadao c
 where c.co_seq_cidadao in (select pr.co_cidadao from tb_prontuario pr where pr.co_prontuario_grupo in (select x.co_prontuario_grupo from tb_pre_natal pn join tb_prontuario x on x.co_seq_prontuario = pn.co_prontuario))
 order by c.co_seq_cidadao
