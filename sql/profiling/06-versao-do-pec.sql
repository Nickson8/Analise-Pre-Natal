-- Versão do PEC: chave VERSAOBANCODADOS de tb_config_sistema e as últimas versões
-- aplicadas pelo Liquibase (tb_migracao), extraídas do nome do arquivo de migração. Só metadados.
select 'tb_config_sistema.VERSAOBANCODADOS' as origem, ds_texto as versao,
       null::timestamp as primeira_execucao, null::timestamp as ultima_execucao, null::bigint as n_migracoes
  from tb_config_sistema
 where co_config_sistema = 'VERSAOBANCODADOS'
union all
select * from (
  select 'tb_migracao' as origem, substring(filename from '(\d+\.\d+\.\d+)') as versao,
         min(dateexecuted), max(dateexecuted), count(*)
    from tb_migracao
   where filename ~ '\d+\.\d+\.\d+'
   group by 2
   order by 4 desc
   limit 6
) ultimas
order by ultima_execucao desc nulls first;
