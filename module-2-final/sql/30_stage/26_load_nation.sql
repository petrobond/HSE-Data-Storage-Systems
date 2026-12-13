-- Объединение стран клиентов и поставщиков пакета; в FULL — все.
INSERT INTO postgresql.stg.nation
  (nationkey, name, regionkey, comment)
SELECT n.nationkey, n.name, n.regionkey, n.comment
FROM tpch.tiny.nation n
WHERE (SELECT load_mode FROM postgresql.stg.run_context) = 'FULL'
   OR n.nationkey IN (
       SELECT nationkey FROM postgresql.stg.customer
       UNION
       SELECT nationkey FROM postgresql.stg.supplier
   );
