-- Inventário de colunas do esquema public: tabela, posição, coluna, tipo e nulabilidade.
-- Inclui visões materializadas (que não aparecem em information_schema.columns). Só metadados.
select c.relname as tabela,
       a.attnum as posicao,
       a.attname as coluna,
       format_type(a.atttypid, a.atttypmod) as tipo,
       not a.attnotnull as nulavel
  from pg_attribute a
  join pg_class c on c.oid = a.attrelid
  join pg_namespace n on n.oid = c.relnamespace
 where n.nspname = 'public' and c.relkind in ('r', 'm', 'p')
   and a.attnum > 0 and not a.attisdropped
 order by c.relname, a.attnum;
