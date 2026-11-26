-- Bairros: bairro do DNE (tb_logradouro → tb_bairro) para o CEP das unidades cujo bairro no CNES vem
-- cortado em 20 caracteres ou não tem par na Região Cidadã, e o bairro guardado no cadastro de unidades do PEC.
-- Evidência das linhas "DNE do CEP da unidade" de data/referencia/bairros.csv. Só metadados de estabelecimentos.
select u.nu_cnes as cnes, u.no_bairro as bairro_pec, u.ds_cep as cep, b.no_bairro as bairro_dne_do_cep
  from tb_unidade_saude u
  left join tb_logradouro l on l.nu_cep = u.ds_cep
  left join tb_bairro b on b.nu_dne = l.co_bairro_dne
 where u.nu_cnes in ('9437800', '9057919', '6593135', '2028514', '3738019', '6022197', '5974739',
                     '2041278', '2046660', '3034410', '0407011', '2046970', '2028875')
 order by u.nu_cnes, b.no_bairro;
