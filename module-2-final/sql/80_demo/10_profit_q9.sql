-- Q9: прибыль по стране поставщика и году заказа.
WITH last_order AS (
  SELECT parent_hk, orderdate FROM (
    SELECT parent_hk, orderdate, row_number() OVER (PARTITION BY parent_hk ORDER BY load_dts DESC) AS rn
    FROM postgresql.dds.sat_order
  ) WHERE rn = 1
),
last_part AS (
  SELECT parent_hk, name FROM (
    SELECT parent_hk, name, row_number() OVER (PARTITION BY parent_hk ORDER BY load_dts DESC) AS rn
    FROM postgresql.dds.sat_part
  ) WHERE rn = 1
),
last_partsupp AS (
  SELECT parent_hk, supplycost FROM (
    SELECT parent_hk, supplycost, row_number() OVER (PARTITION BY parent_hk ORDER BY load_dts DESC) AS rn
    FROM postgresql.dds.sat_partsupp
  ) WHERE rn = 1
),
last_lineitem AS (
  SELECT parent_hk, quantity, extendedprice, discount FROM (
    SELECT parent_hk, quantity, extendedprice, discount,
           row_number() OVER (PARTITION BY parent_hk ORDER BY load_dts DESC) AS rn
    FROM postgresql.dds.sat_lineitem
  ) WHERE rn = 1
),
last_nation AS (
  SELECT parent_hk, name FROM (
    SELECT parent_hk, name, row_number() OVER (PARTITION BY parent_hk ORDER BY load_dts DESC) AS rn
    FROM postgresql.dds.sat_nation
  ) WHERE rn = 1
),
last_region AS (
  SELECT parent_hk, name FROM (
    SELECT parent_hk, name, row_number() OVER (PARTITION BY parent_hk ORDER BY load_dts DESC) AS rn
    FROM postgresql.dds.sat_region
  ) WHERE rn = 1
),
dds_q9 AS (
  SELECT sn.name AS nation,
         CAST(extract(year FROM so.orderdate) AS INTEGER) AS o_year,
         CAST(sum(sl.extendedprice * (1 - sl.discount) - ps.supplycost * sl.quantity) AS DECIMAL(38,2)) AS amount
  FROM postgresql.dds.lnk_lineitem li
  JOIN last_lineitem sl ON sl.parent_hk = li.hk
  JOIN postgresql.dds.hub_order ho ON ho.hk = li.order_hk
  JOIN last_order so ON so.parent_hk = ho.hk
  JOIN postgresql.dds.hub_part hp ON hp.hk = li.part_hk
  JOIN last_part sp ON sp.parent_hk = hp.hk
  JOIN postgresql.dds.hub_supplier hs ON hs.hk = li.supplier_hk
  JOIN postgresql.dds.lnk_part_supplier lps
    ON lps.part_hk = li.part_hk AND lps.supplier_hk = li.supplier_hk
  JOIN last_partsupp ps ON ps.parent_hk = lps.hk
  JOIN postgresql.dds.lnk_supplier_nation lsn ON lsn.supplier_hk = hs.hk
  JOIN postgresql.dds.hub_nation hn ON hn.hk = lsn.nation_hk
  JOIN last_nation sn ON sn.parent_hk = hn.hk
  JOIN postgresql.dds.lnk_nation_region lnr ON lnr.nation_hk = hn.hk
  JOIN postgresql.dds.hub_region hr ON hr.hk = lnr.region_hk
  JOIN last_region sr ON sr.parent_hk = hr.hk
  WHERE sr.name = 'EUROPE' AND sp.name LIKE '%green%'
  GROUP BY sn.name, extract(year FROM so.orderdate)
),
src_q9 AS (
  SELECT n.name AS nation,
         CAST(extract(year FROM o.orderdate) AS INTEGER) AS o_year,
         CAST(sum(CAST(l.extendedprice AS DECIMAL(18,2)) * (1 - CAST(l.discount AS DECIMAL(18,2)))
                  - CAST(ps.supplycost AS DECIMAL(18,2)) * CAST(l.quantity AS DECIMAL(18,2)))
              AS DECIMAL(38,2)) AS amount
  FROM tpch.tiny.part p
  JOIN tpch.tiny.lineitem l ON p.partkey = l.partkey
  JOIN tpch.tiny.supplier s ON s.suppkey = l.suppkey
  JOIN tpch.tiny.partsupp ps ON ps.partkey = l.partkey AND ps.suppkey = l.suppkey
  JOIN tpch.tiny.orders o ON o.orderkey = l.orderkey
  JOIN tpch.tiny.nation n ON s.nationkey = n.nationkey
  JOIN tpch.tiny.region r ON n.regionkey = r.regionkey
  WHERE r.name = 'EUROPE' AND p.name LIKE '%green%'
  GROUP BY n.name, extract(year FROM o.orderdate)
),
diff AS (
  (SELECT * FROM src_q9 EXCEPT ALL SELECT * FROM dds_q9)
  UNION ALL
  (SELECT * FROM dds_q9 EXCEPT ALL SELECT * FROM src_q9)
)
SELECT 'dds' AS side, nation, o_year, amount FROM dds_q9
UNION ALL
SELECT 'source', nation, o_year, amount FROM src_q9
UNION ALL
SELECT 'compare_diff_rows', CAST(NULL AS varchar), CAST(NULL AS integer), CAST(count(*) AS DECIMAL(38,2)) FROM diff
ORDER BY side, nation, o_year;
