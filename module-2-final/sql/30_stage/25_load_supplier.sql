-- Поставщики, встреченные в позициях выбранных заказов; в FULL — все.
INSERT INTO postgresql.stg.supplier
  (suppkey, name, address, nationkey, phone, acctbal, comment)
SELECT s.suppkey, s.name, s.address, s.nationkey, s.phone, s.acctbal, s.comment
FROM tpch.tiny.supplier s
WHERE (SELECT load_mode FROM postgresql.stg.run_context) = 'FULL'
   OR EXISTS (SELECT 1 FROM postgresql.stg.lineitem l WHERE l.suppkey = s.suppkey);
