-- Клиенты выбранных заказов; в FULL — все, включая клиентов без заказов.
INSERT INTO postgresql.stg.customer
  (custkey, name, address, nationkey, phone, acctbal, mktsegment, comment)
SELECT custkey, name, address, nationkey, phone, acctbal, mktsegment, comment
FROM tpch.tiny.customer
WHERE (SELECT load_mode FROM postgresql.stg.run_context) = 'FULL'
   OR custkey IN (SELECT custkey FROM postgresql.stg.orders);
