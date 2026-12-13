-- Фактические физические ограничения схемы dds из каталога PostgreSQL.
SELECT * FROM TABLE(postgresql.system.query(query => '
  SELECT c.conname, c.contype,
         c.conrelid::regclass::text AS table_name,
         pg_get_constraintdef(c.oid) AS definition
  FROM pg_constraint c
  JOIN pg_namespace n ON n.oid = c.connamespace
  WHERE n.nspname = ''dds''
  ORDER BY table_name, c.conname
'));
