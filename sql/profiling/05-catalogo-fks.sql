-- Chaves estrangeiras declaradas no esquema public (uma linha por FK; colunas na ordem da chave).
-- As FKs lógicas dos fatos (tb_fat_* → tb_dim_*) em geral não são declaradas. Só metadados.
select cl.relname as tabela,
       con.conname as restricao,
       (select string_agg(a.attname, ', ' order by k.ord)
          from unnest(con.conkey) with ordinality k(attnum, ord)
          join pg_attribute a on a.attrelid = con.conrelid and a.attnum = k.attnum) as colunas,
       rf.relname as tabela_referenciada,
       (select string_agg(a.attname, ', ' order by k.ord)
          from unnest(con.confkey) with ordinality k(attnum, ord)
          join pg_attribute a on a.attrelid = con.confrelid and a.attnum = k.attnum) as colunas_referenciadas
  from pg_constraint con
  join pg_class cl on cl.oid = con.conrelid
  join pg_class rf on rf.oid = con.confrelid
  join pg_namespace n on n.oid = cl.relnamespace
 where con.contype = 'f' and n.nspname = 'public'
 order by cl.relname, con.conname;
