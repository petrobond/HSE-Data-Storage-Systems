-- История изменения закупочной цены пары (partkey, suppkey).
WITH versions AS (
  SELECT v.parent_hk, v.load_dts, v.run_id, v.availqty, v.supplycost,
         lead(v.load_dts) OVER (PARTITION BY v.parent_hk ORDER BY v.load_dts) AS valid_to
  FROM postgresql.dds.sat_partsupp v
)
SELECT p.partkey, s.suppkey, v.load_dts, v.valid_to, v.availqty, v.supplycost, v.run_id
FROM versions v
JOIN postgresql.dds.lnk_part_supplier l ON l.hk = v.parent_hk
JOIN postgresql.dds.hub_part p ON p.hk = l.part_hk
JOIN postgresql.dds.hub_supplier s ON s.hk = l.supplier_hk
WHERE v.parent_hk IN (
  SELECT parent_hk FROM postgresql.dds.sat_partsupp
  GROUP BY parent_hk HAVING count(*) > 1
)
ORDER BY p.partkey, s.suppkey, v.load_dts;
