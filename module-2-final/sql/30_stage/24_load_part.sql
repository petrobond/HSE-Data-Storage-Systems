-- Детали, встреченные в позициях выбранных заказов; в FULL — все.
INSERT INTO postgresql.stg.part
  (partkey, name, mfgr, brand, type, size, container, retailprice, comment)
SELECT p.partkey, p.name, p.mfgr, p.brand, p.type, p.size, p.container, p.retailprice, p.comment
FROM tpch.tiny.part p
WHERE (SELECT load_mode FROM postgresql.stg.run_context) = 'FULL'
   OR EXISTS (SELECT 1 FROM postgresql.stg.lineitem l WHERE l.partkey = p.partkey);
