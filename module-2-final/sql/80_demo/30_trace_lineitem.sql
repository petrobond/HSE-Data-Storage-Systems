-- Трассировка одной позиции: от заказа и детали до цены пары и run_id звеньев.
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
  SELECT parent_hk, supplycost, run_id, load_dts FROM (
    SELECT parent_hk, supplycost, run_id, load_dts,
           row_number() OVER (PARTITION BY parent_hk ORDER BY load_dts DESC) AS rn
    FROM postgresql.dds.sat_partsupp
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
last_lineitem AS (
  SELECT parent_hk, quantity, extendedprice, discount, run_id, load_dts FROM (
    SELECT parent_hk, quantity, extendedprice, discount, run_id, load_dts,
           row_number() OVER (PARTITION BY parent_hk ORDER BY load_dts DESC) AS rn
    FROM postgresql.dds.sat_lineitem
  ) WHERE rn = 1
)
SELECT o.orderkey, l.linenumber, p.partkey, s.suppkey,
       so.orderdate, sp.name AS part_name, sn.name AS supplier_nation, sr.name AS supplier_region,
       sl.quantity, sl.extendedprice, sl.discount, ps.supplycost,
       l.record_source AS link_record_source, l.run_id AS link_run_id, l.load_dts AS link_load_dts,
       sl.run_id AS lineitem_sat_run_id, sl.load_dts AS lineitem_sat_load_dts,
       ps.run_id AS partsupp_sat_run_id, ps.load_dts AS partsupp_sat_load_dts
FROM postgresql.dds.lnk_lineitem l
JOIN postgresql.dds.hub_order o ON o.hk = l.order_hk
JOIN postgresql.dds.hub_part p ON p.hk = l.part_hk
JOIN postgresql.dds.hub_supplier s ON s.hk = l.supplier_hk
JOIN postgresql.dds.lnk_part_supplier lps
  ON lps.part_hk = l.part_hk AND lps.supplier_hk = l.supplier_hk
JOIN postgresql.dds.lnk_supplier_nation lsn ON lsn.supplier_hk = s.hk
JOIN postgresql.dds.hub_nation hn ON hn.hk = lsn.nation_hk
JOIN postgresql.dds.lnk_nation_region lnr ON lnr.nation_hk = hn.hk
JOIN postgresql.dds.hub_region hr ON hr.hk = lnr.region_hk
JOIN last_order so ON so.parent_hk = o.hk
JOIN last_part sp ON sp.parent_hk = p.hk
JOIN last_partsupp ps ON ps.parent_hk = lps.hk
JOIN last_nation sn ON sn.parent_hk = hn.hk
JOIN last_region sr ON sr.parent_hk = hr.hk
JOIN last_lineitem sl ON sl.parent_hk = l.hk
WHERE sp.name LIKE '%green%' AND sr.name = 'EUROPE'
ORDER BY o.orderkey, l.linenumber
LIMIT 1;
