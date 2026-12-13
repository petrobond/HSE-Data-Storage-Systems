-- Сверка восстановленных отношений с источником. Один INSERT на отношение,
-- чтобы Trino не упёрся в лимит стадий. Ожидание: FULL, если был успешный
-- FULL или текущий режим FULL; иначе успешные DAY и текущая дата.

INSERT INTO postgresql.audit.reconcile_result (run_id, relation, diff_rows, checked_dts)
WITH ctx AS (
  SELECT load_mode, batch_date, run_id FROM postgresql.stg.run_context
),
mode_state AS (
  SELECT EXISTS (
           SELECT 1 FROM postgresql.audit.run_events
           WHERE event = 'COMPLETED' AND load_mode = 'FULL'
         ) OR (SELECT load_mode = 'FULL' FROM ctx) AS is_full
),
days AS (
  SELECT batch_date FROM postgresql.audit.run_events WHERE event = 'COMPLETED' AND load_mode = 'DAY'
  UNION
  SELECT batch_date FROM ctx WHERE load_mode = 'DAY'
),
sel_orders AS (
  SELECT o.orderkey, o.custkey FROM tpch.tiny.orders o
  WHERE (SELECT is_full FROM mode_state) OR o.orderdate IN (SELECT batch_date FROM days)
),
sel_customer AS (
  SELECT c.* FROM tpch.tiny.customer c
  WHERE (SELECT is_full FROM mode_state) OR c.custkey IN (SELECT custkey FROM sel_orders)
),
sel_supplier AS (
  SELECT s.* FROM tpch.tiny.supplier s
  WHERE (SELECT is_full FROM mode_state) OR s.suppkey IN (
    SELECT l.suppkey FROM tpch.tiny.lineitem l
    WHERE (SELECT is_full FROM mode_state) OR l.orderkey IN (SELECT orderkey FROM sel_orders)
  )
),
last_region AS (
  SELECT parent_hk, name, comment FROM (
    SELECT parent_hk, name, comment,
           row_number() OVER (PARTITION BY parent_hk ORDER BY load_dts DESC) AS rn
    FROM postgresql.dds.sat_region
  ) WHERE rn = 1
),
exp_region AS (

  SELECT r.regionkey, r.name, r.comment
  FROM tpch.tiny.region r
  WHERE (SELECT is_full FROM mode_state)
     OR r.regionkey IN (
       SELECT n.regionkey FROM tpch.tiny.nation n
       WHERE (SELECT is_full FROM mode_state)
          OR n.nationkey IN (
            SELECT nationkey FROM sel_customer
            UNION
            SELECT nationkey FROM sel_supplier
          )
     )

),
cur_region AS (

  SELECT h.regionkey, s.name, s.comment
  FROM postgresql.dds.hub_region h
  JOIN last_region s ON s.parent_hk = h.hk

),
diff_region AS (
  (SELECT * FROM exp_region EXCEPT ALL SELECT * FROM cur_region)
  UNION ALL
  (SELECT * FROM cur_region EXCEPT ALL SELECT * FROM exp_region)
)
SELECT (SELECT run_id FROM ctx), 'region', count(*), current_timestamp(6)
FROM diff_region;

INSERT INTO postgresql.audit.reconcile_result (run_id, relation, diff_rows, checked_dts)
WITH ctx AS (
  SELECT load_mode, batch_date, run_id FROM postgresql.stg.run_context
),
mode_state AS (
  SELECT EXISTS (
           SELECT 1 FROM postgresql.audit.run_events
           WHERE event = 'COMPLETED' AND load_mode = 'FULL'
         ) OR (SELECT load_mode = 'FULL' FROM ctx) AS is_full
),
days AS (
  SELECT batch_date FROM postgresql.audit.run_events WHERE event = 'COMPLETED' AND load_mode = 'DAY'
  UNION
  SELECT batch_date FROM ctx WHERE load_mode = 'DAY'
),
sel_orders AS (
  SELECT o.orderkey, o.custkey FROM tpch.tiny.orders o
  WHERE (SELECT is_full FROM mode_state) OR o.orderdate IN (SELECT batch_date FROM days)
),
sel_customer AS (
  SELECT c.* FROM tpch.tiny.customer c
  WHERE (SELECT is_full FROM mode_state) OR c.custkey IN (SELECT custkey FROM sel_orders)
),
sel_supplier AS (
  SELECT s.* FROM tpch.tiny.supplier s
  WHERE (SELECT is_full FROM mode_state) OR s.suppkey IN (
    SELECT l.suppkey FROM tpch.tiny.lineitem l
    WHERE (SELECT is_full FROM mode_state) OR l.orderkey IN (SELECT orderkey FROM sel_orders)
  )
),
last_nation AS (
  SELECT parent_hk, name, comment FROM (
    SELECT parent_hk, name, comment,
           row_number() OVER (PARTITION BY parent_hk ORDER BY load_dts DESC) AS rn
    FROM postgresql.dds.sat_nation
  ) WHERE rn = 1
),
exp_nation AS (

  SELECT n.nationkey, n.name, n.regionkey, n.comment
  FROM tpch.tiny.nation n
  WHERE (SELECT is_full FROM mode_state)
     OR n.nationkey IN (
       SELECT nationkey FROM sel_customer
       UNION
       SELECT nationkey FROM sel_supplier
     )

),
cur_nation AS (

  SELECT n.nationkey, s.name, r.regionkey, s.comment
  FROM postgresql.dds.hub_nation n
  JOIN last_nation s ON s.parent_hk = n.hk
  JOIN postgresql.dds.lnk_nation_region l ON l.nation_hk = n.hk
  JOIN postgresql.dds.hub_region r ON r.hk = l.region_hk

),
diff_nation AS (
  (SELECT * FROM exp_nation EXCEPT ALL SELECT * FROM cur_nation)
  UNION ALL
  (SELECT * FROM cur_nation EXCEPT ALL SELECT * FROM exp_nation)
)
SELECT (SELECT run_id FROM ctx), 'nation', count(*), current_timestamp(6)
FROM diff_nation;

INSERT INTO postgresql.audit.reconcile_result (run_id, relation, diff_rows, checked_dts)
WITH ctx AS (
  SELECT load_mode, batch_date, run_id FROM postgresql.stg.run_context
),
mode_state AS (
  SELECT EXISTS (
           SELECT 1 FROM postgresql.audit.run_events
           WHERE event = 'COMPLETED' AND load_mode = 'FULL'
         ) OR (SELECT load_mode = 'FULL' FROM ctx) AS is_full
),
days AS (
  SELECT batch_date FROM postgresql.audit.run_events WHERE event = 'COMPLETED' AND load_mode = 'DAY'
  UNION
  SELECT batch_date FROM ctx WHERE load_mode = 'DAY'
),
sel_orders AS (
  SELECT o.orderkey, o.custkey FROM tpch.tiny.orders o
  WHERE (SELECT is_full FROM mode_state) OR o.orderdate IN (SELECT batch_date FROM days)
),
last_customer AS (
  SELECT parent_hk, name, address, phone, acctbal, mktsegment, comment FROM (
    SELECT parent_hk, name, address, phone, acctbal, mktsegment, comment,
           row_number() OVER (PARTITION BY parent_hk ORDER BY load_dts DESC) AS rn
    FROM postgresql.dds.sat_customer
  ) WHERE rn = 1
),
exp_customer AS (

  SELECT c.custkey, c.name, c.address, c.nationkey, c.phone,
         CAST(c.acctbal AS DECIMAL(18,2)) AS acctbal, c.mktsegment, c.comment
  FROM tpch.tiny.customer c
  WHERE (SELECT is_full FROM mode_state)
     OR c.custkey IN (SELECT custkey FROM sel_orders)

),
cur_customer AS (

  SELECT c.custkey, s.name, s.address, n.nationkey, s.phone, s.acctbal, s.mktsegment, s.comment
  FROM postgresql.dds.hub_customer c
  JOIN last_customer s ON s.parent_hk = c.hk
  JOIN postgresql.dds.lnk_customer_nation l ON l.customer_hk = c.hk
  JOIN postgresql.dds.hub_nation n ON n.hk = l.nation_hk

),
diff_customer AS (
  (SELECT * FROM exp_customer EXCEPT ALL SELECT * FROM cur_customer)
  UNION ALL
  (SELECT * FROM cur_customer EXCEPT ALL SELECT * FROM exp_customer)
)
SELECT (SELECT run_id FROM ctx), 'customer', count(*), current_timestamp(6)
FROM diff_customer;

INSERT INTO postgresql.audit.reconcile_result (run_id, relation, diff_rows, checked_dts)
WITH ctx AS (
  SELECT load_mode, batch_date, run_id FROM postgresql.stg.run_context
),
mode_state AS (
  SELECT EXISTS (
           SELECT 1 FROM postgresql.audit.run_events
           WHERE event = 'COMPLETED' AND load_mode = 'FULL'
         ) OR (SELECT load_mode = 'FULL' FROM ctx) AS is_full
),
days AS (
  SELECT batch_date FROM postgresql.audit.run_events WHERE event = 'COMPLETED' AND load_mode = 'DAY'
  UNION
  SELECT batch_date FROM ctx WHERE load_mode = 'DAY'
),
sel_orders AS (
  SELECT o.orderkey, o.custkey FROM tpch.tiny.orders o
  WHERE (SELECT is_full FROM mode_state) OR o.orderdate IN (SELECT batch_date FROM days)
),
sel_lineitem AS (
  SELECT l.* FROM tpch.tiny.lineitem l
  WHERE (SELECT is_full FROM mode_state) OR l.orderkey IN (SELECT orderkey FROM sel_orders)
),
last_supplier AS (
  SELECT parent_hk, name, address, phone, acctbal, comment FROM (
    SELECT parent_hk, name, address, phone, acctbal, comment,
           row_number() OVER (PARTITION BY parent_hk ORDER BY load_dts DESC) AS rn
    FROM postgresql.dds.sat_supplier
  ) WHERE rn = 1
),
exp_supplier AS (

  SELECT s.suppkey, s.name, s.address, s.nationkey, s.phone,
         CAST(s.acctbal AS DECIMAL(18,2)) AS acctbal, s.comment
  FROM tpch.tiny.supplier s
  WHERE (SELECT is_full FROM mode_state)
     OR s.suppkey IN (SELECT suppkey FROM sel_lineitem)

),
cur_supplier AS (

  SELECT s.suppkey, a.name, a.address, n.nationkey, a.phone, a.acctbal, a.comment
  FROM postgresql.dds.hub_supplier s
  JOIN last_supplier a ON a.parent_hk = s.hk
  JOIN postgresql.dds.lnk_supplier_nation l ON l.supplier_hk = s.hk
  JOIN postgresql.dds.hub_nation n ON n.hk = l.nation_hk

),
diff_supplier AS (
  (SELECT * FROM exp_supplier EXCEPT ALL SELECT * FROM cur_supplier)
  UNION ALL
  (SELECT * FROM cur_supplier EXCEPT ALL SELECT * FROM exp_supplier)
)
SELECT (SELECT run_id FROM ctx), 'supplier', count(*), current_timestamp(6)
FROM diff_supplier;

INSERT INTO postgresql.audit.reconcile_result (run_id, relation, diff_rows, checked_dts)
WITH ctx AS (
  SELECT load_mode, batch_date, run_id FROM postgresql.stg.run_context
),
mode_state AS (
  SELECT EXISTS (
           SELECT 1 FROM postgresql.audit.run_events
           WHERE event = 'COMPLETED' AND load_mode = 'FULL'
         ) OR (SELECT load_mode = 'FULL' FROM ctx) AS is_full
),
days AS (
  SELECT batch_date FROM postgresql.audit.run_events WHERE event = 'COMPLETED' AND load_mode = 'DAY'
  UNION
  SELECT batch_date FROM ctx WHERE load_mode = 'DAY'
),
sel_orders AS (
  SELECT o.orderkey, o.custkey FROM tpch.tiny.orders o
  WHERE (SELECT is_full FROM mode_state) OR o.orderdate IN (SELECT batch_date FROM days)
),
sel_lineitem AS (
  SELECT l.* FROM tpch.tiny.lineitem l
  WHERE (SELECT is_full FROM mode_state) OR l.orderkey IN (SELECT orderkey FROM sel_orders)
),
last_part AS (
  SELECT parent_hk, name, mfgr, brand, type, size, container, retailprice, comment FROM (
    SELECT parent_hk, name, mfgr, brand, type, size, container, retailprice, comment,
           row_number() OVER (PARTITION BY parent_hk ORDER BY load_dts DESC) AS rn
    FROM postgresql.dds.sat_part
  ) WHERE rn = 1
),
exp_part AS (

  SELECT p.partkey, p.name, p.mfgr, p.brand, p.type, p.size, p.container,
         CAST(p.retailprice AS DECIMAL(18,2)) AS retailprice, p.comment
  FROM tpch.tiny.part p
  WHERE (SELECT is_full FROM mode_state)
     OR p.partkey IN (SELECT partkey FROM sel_lineitem)

),
cur_part AS (

  SELECT p.partkey, s.name, s.mfgr, s.brand, s.type, s.size, s.container, s.retailprice, s.comment
  FROM postgresql.dds.hub_part p
  JOIN last_part s ON s.parent_hk = p.hk

),
diff_part AS (
  (SELECT * FROM exp_part EXCEPT ALL SELECT * FROM cur_part)
  UNION ALL
  (SELECT * FROM cur_part EXCEPT ALL SELECT * FROM exp_part)
)
SELECT (SELECT run_id FROM ctx), 'part', count(*), current_timestamp(6)
FROM diff_part;

INSERT INTO postgresql.audit.reconcile_result (run_id, relation, diff_rows, checked_dts)
WITH ctx AS (
  SELECT load_mode, batch_date, run_id FROM postgresql.stg.run_context
),
mode_state AS (
  SELECT EXISTS (
           SELECT 1 FROM postgresql.audit.run_events
           WHERE event = 'COMPLETED' AND load_mode = 'FULL'
         ) OR (SELECT load_mode = 'FULL' FROM ctx) AS is_full
),
days AS (
  SELECT batch_date FROM postgresql.audit.run_events WHERE event = 'COMPLETED' AND load_mode = 'DAY'
  UNION
  SELECT batch_date FROM ctx WHERE load_mode = 'DAY'
),
sel_orders AS (
  SELECT o.orderkey, o.custkey FROM tpch.tiny.orders o
  WHERE (SELECT is_full FROM mode_state) OR o.orderdate IN (SELECT batch_date FROM days)
),
sel_lineitem AS (
  SELECT l.* FROM tpch.tiny.lineitem l
  WHERE (SELECT is_full FROM mode_state) OR l.orderkey IN (SELECT orderkey FROM sel_orders)
),
last_partsupp AS (
  SELECT parent_hk, availqty, supplycost, comment FROM (
    SELECT parent_hk, availqty, supplycost, comment,
           row_number() OVER (PARTITION BY parent_hk ORDER BY load_dts DESC) AS rn
    FROM postgresql.dds.sat_partsupp
  ) WHERE rn = 1
),
exp_partsupp AS (

  SELECT ps.partkey, ps.suppkey, ps.availqty,
         CAST(ps.supplycost AS DECIMAL(18,2)) AS supplycost, ps.comment
  FROM tpch.tiny.partsupp ps
  WHERE (SELECT is_full FROM mode_state)
     OR EXISTS (
       SELECT 1 FROM sel_lineitem l
       WHERE l.partkey = ps.partkey AND l.suppkey = ps.suppkey
     )

),
cur_partsupp AS (

  SELECT p.partkey, s.suppkey, ps.availqty, ps.supplycost, ps.comment
  FROM postgresql.dds.lnk_part_supplier l
  JOIN postgresql.dds.hub_part p ON p.hk = l.part_hk
  JOIN postgresql.dds.hub_supplier s ON s.hk = l.supplier_hk
  JOIN last_partsupp ps ON ps.parent_hk = l.hk

),
diff_partsupp AS (
  (SELECT * FROM exp_partsupp EXCEPT ALL SELECT * FROM cur_partsupp)
  UNION ALL
  (SELECT * FROM cur_partsupp EXCEPT ALL SELECT * FROM exp_partsupp)
)
SELECT (SELECT run_id FROM ctx), 'partsupp', count(*), current_timestamp(6)
FROM diff_partsupp;

INSERT INTO postgresql.audit.reconcile_result (run_id, relation, diff_rows, checked_dts)
WITH ctx AS (
  SELECT load_mode, batch_date, run_id FROM postgresql.stg.run_context
),
mode_state AS (
  SELECT EXISTS (
           SELECT 1 FROM postgresql.audit.run_events
           WHERE event = 'COMPLETED' AND load_mode = 'FULL'
         ) OR (SELECT load_mode = 'FULL' FROM ctx) AS is_full
),
days AS (
  SELECT batch_date FROM postgresql.audit.run_events WHERE event = 'COMPLETED' AND load_mode = 'DAY'
  UNION
  SELECT batch_date FROM ctx WHERE load_mode = 'DAY'
),
sel_orders AS (
  SELECT o.orderkey, o.custkey FROM tpch.tiny.orders o
  WHERE (SELECT is_full FROM mode_state) OR o.orderdate IN (SELECT batch_date FROM days)
),
last_order AS (
  SELECT parent_hk, orderstatus, totalprice, orderdate, orderpriority, clerk, shippriority, comment FROM (
    SELECT parent_hk, orderstatus, totalprice, orderdate, orderpriority, clerk, shippriority, comment,
           row_number() OVER (PARTITION BY parent_hk ORDER BY load_dts DESC) AS rn
    FROM postgresql.dds.sat_order
  ) WHERE rn = 1
),
exp_orders AS (

  SELECT o.orderkey, o.custkey, o.orderstatus, CAST(o.totalprice AS DECIMAL(18,2)) AS totalprice,
         o.orderdate, o.orderpriority, o.clerk, o.shippriority, o.comment
  FROM tpch.tiny.orders o
  WHERE (SELECT is_full FROM mode_state)
     OR o.orderdate IN (SELECT batch_date FROM days)

),
cur_orders AS (

  SELECT o.orderkey, c.custkey, s.orderstatus, s.totalprice, s.orderdate, s.orderpriority,
         s.clerk, s.shippriority, s.comment
  FROM postgresql.dds.hub_order o
  JOIN last_order s ON s.parent_hk = o.hk
  JOIN postgresql.dds.lnk_order_customer l ON l.order_hk = o.hk
  JOIN postgresql.dds.hub_customer c ON c.hk = l.customer_hk

),
diff_orders AS (
  (SELECT * FROM exp_orders EXCEPT ALL SELECT * FROM cur_orders)
  UNION ALL
  (SELECT * FROM cur_orders EXCEPT ALL SELECT * FROM exp_orders)
)
SELECT (SELECT run_id FROM ctx), 'orders', count(*), current_timestamp(6)
FROM diff_orders;

INSERT INTO postgresql.audit.reconcile_result (run_id, relation, diff_rows, checked_dts)
WITH ctx AS (
  SELECT load_mode, batch_date, run_id FROM postgresql.stg.run_context
),
mode_state AS (
  SELECT EXISTS (
           SELECT 1 FROM postgresql.audit.run_events
           WHERE event = 'COMPLETED' AND load_mode = 'FULL'
         ) OR (SELECT load_mode = 'FULL' FROM ctx) AS is_full
),
days AS (
  SELECT batch_date FROM postgresql.audit.run_events WHERE event = 'COMPLETED' AND load_mode = 'DAY'
  UNION
  SELECT batch_date FROM ctx WHERE load_mode = 'DAY'
),
sel_orders AS (
  SELECT o.orderkey, o.custkey FROM tpch.tiny.orders o
  WHERE (SELECT is_full FROM mode_state) OR o.orderdate IN (SELECT batch_date FROM days)
),
sel_lineitem AS (
  SELECT l.* FROM tpch.tiny.lineitem l
  WHERE (SELECT is_full FROM mode_state) OR l.orderkey IN (SELECT orderkey FROM sel_orders)
),
last_lineitem AS (
  SELECT parent_hk, quantity, extendedprice, discount, tax, returnflag, linestatus,
         shipdate, commitdate, receiptdate, shipinstruct, shipmode, comment FROM (
    SELECT parent_hk, quantity, extendedprice, discount, tax, returnflag, linestatus,
           shipdate, commitdate, receiptdate, shipinstruct, shipmode, comment,
           row_number() OVER (PARTITION BY parent_hk ORDER BY load_dts DESC) AS rn
    FROM postgresql.dds.sat_lineitem
  ) WHERE rn = 1
),
exp_lineitem AS (

  SELECT l.orderkey, l.partkey, l.suppkey, l.linenumber,
         CAST(l.quantity AS DECIMAL(18,2)) AS quantity,
         CAST(l.extendedprice AS DECIMAL(18,2)) AS extendedprice,
         CAST(l.discount AS DECIMAL(18,2)) AS discount,
         CAST(l.tax AS DECIMAL(18,2)) AS tax,
         l.returnflag, l.linestatus, l.shipdate, l.commitdate, l.receiptdate,
         l.shipinstruct, l.shipmode, l.comment
  FROM sel_lineitem l

),
cur_lineitem AS (

  SELECT o.orderkey, p.partkey, s.suppkey, l.linenumber,
         li.quantity, li.extendedprice, li.discount, li.tax, li.returnflag, li.linestatus,
         li.shipdate, li.commitdate, li.receiptdate, li.shipinstruct, li.shipmode, li.comment
  FROM postgresql.dds.lnk_lineitem l
  JOIN postgresql.dds.hub_order o ON o.hk = l.order_hk
  JOIN postgresql.dds.hub_part p ON p.hk = l.part_hk
  JOIN postgresql.dds.hub_supplier s ON s.hk = l.supplier_hk
  JOIN last_lineitem li ON li.parent_hk = l.hk

),
diff_lineitem AS (
  (SELECT * FROM exp_lineitem EXCEPT ALL SELECT * FROM cur_lineitem)
  UNION ALL
  (SELECT * FROM cur_lineitem EXCEPT ALL SELECT * FROM exp_lineitem)
)
SELECT (SELECT run_id FROM ctx), 'lineitem', count(*), current_timestamp(6)
FROM diff_lineitem;

-- Остановка при любом расхождении; при успехе результат 1.
SELECT CAST(MAX(CASE WHEN diff_rows = 0 THEN '1' ELSE 'RECONCILIATION FAILED' END) AS BIGINT)
FROM postgresql.audit.reconcile_result
WHERE run_id = (SELECT run_id FROM postgresql.stg.run_context);
