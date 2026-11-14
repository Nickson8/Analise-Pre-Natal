-- Inventário de tabelas e visões materializadas do esquema public:
-- família (pelo prefixo do nome), linhas estimadas (pg_class.reltuples, sem contar linha a linha),
-- tamanho total (com índices e TOAST) e número de colunas. Só metadados.
select c.relname as tabela,
       case c.relkind when 'r' then 'tabela' when 'm' then 'visao_materializada' when 'p' then 'particionada' end as tipo,
       case
         when c.relname like 'tb\_fat\_%' then 'fato'
         when c.relname like 'tb\_dim\_%' then 'dimensao'
         when c.relname like 'tb\_%'      then 'tb'
         when c.relname like 'tl\_%'      then 'tl (historico Envers)'
         when c.relname like 'ta\_%'      then 'ta (auditoria)'
         when c.relname like 'rl\_%'      then 'rl (relacionamento)'
         else 'outra'
       end as familia,
       greatest(c.reltuples, 0)::bigint as linhas_est,
       pg_total_relation_size(c.oid) as bytes,
       (select count(*) from pg_attribute a where a.attrelid = c.oid and a.attnum > 0 and not a.attisdropped) as n_colunas
  from pg_class c
  join pg_namespace n on n.oid = c.relnamespace
 where n.nspname = 'public' and c.relkind in ('r', 'm', 'p')
 order by c.relname;
