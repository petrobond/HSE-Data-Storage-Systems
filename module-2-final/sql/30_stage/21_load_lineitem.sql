-- Все позиции выбранных заказов, независимо от дат отгрузки.
INSERT INTO postgresql.stg.lineitem
  (orderkey, partkey, suppkey, linenumber, quantity, extendedprice, discount, tax,
   returnflag, linestatus, shipdate, commitdate, receiptdate, shipinstruct, shipmode, comment)
SELECT orderkey, partkey, suppkey, linenumber, quantity, extendedprice, discount, tax,
       returnflag, linestatus, shipdate, commitdate, receiptdate, shipinstruct, shipmode, comment
FROM tpch.tiny.lineitem
WHERE (SELECT load_mode FROM postgresql.stg.run_context) = 'FULL'
   OR orderkey IN (SELECT orderkey FROM postgresql.stg.orders);
