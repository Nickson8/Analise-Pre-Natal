-- Verificação da conexão: versão, role e modo somente leitura.
select version() as versao,
       current_user as role,
       current_setting('default_transaction_read_only') as somente_leitura_padrao,
       current_setting('transaction_read_only') as somente_leitura_atual;
