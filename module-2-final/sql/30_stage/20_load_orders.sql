-- DAY: только заказы выбранной даты. FULL: все заказы.
INSERT INTO postgresql.stg.orders
  (orderkey, custkey, orderstatus, totalprice, orderdate, orderpriority, clerk, shippriority, comment)
SELECT orderkey, custkey, orderstatus, totalprice, orderdate, orderpriority, clerk, shippriority, comment
FROM tpch.tiny.orders
WHERE (SELECT load_mode FROM postgresql.stg.run_context) = 'FULL'
   OR orderdate = (SELECT batch_date FROM postgresql.stg.run_context);
