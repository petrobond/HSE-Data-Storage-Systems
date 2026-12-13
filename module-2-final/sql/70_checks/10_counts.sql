-- Счётчики по группам: один UNION на группу, чтобы не превысить лимит стадий Trino.
SELECT 'stg.region' AS object_name, count(*) AS rows FROM postgresql.stg.region
UNION ALL SELECT 'stg.nation', count(*) FROM postgresql.stg.nation
UNION ALL SELECT 'stg.customer', count(*) FROM postgresql.stg.customer
UNION ALL SELECT 'stg.supplier', count(*) FROM postgresql.stg.supplier
UNION ALL SELECT 'stg.part', count(*) FROM postgresql.stg.part
UNION ALL SELECT 'stg.partsupp', count(*) FROM postgresql.stg.partsupp
UNION ALL SELECT 'stg.orders', count(*) FROM postgresql.stg.orders
UNION ALL SELECT 'stg.lineitem', count(*) FROM postgresql.stg.lineitem
ORDER BY 1;

SELECT 'dds.hub_region' AS object_name, count(*) AS rows FROM postgresql.dds.hub_region
UNION ALL SELECT 'dds.hub_nation', count(*) FROM postgresql.dds.hub_nation
UNION ALL SELECT 'dds.hub_customer', count(*) FROM postgresql.dds.hub_customer
UNION ALL SELECT 'dds.hub_supplier', count(*) FROM postgresql.dds.hub_supplier
UNION ALL SELECT 'dds.hub_part', count(*) FROM postgresql.dds.hub_part
UNION ALL SELECT 'dds.hub_order', count(*) FROM postgresql.dds.hub_order
ORDER BY 1;

SELECT 'dds.lnk_nation_region' AS object_name, count(*) AS rows FROM postgresql.dds.lnk_nation_region
UNION ALL SELECT 'dds.lnk_customer_nation', count(*) FROM postgresql.dds.lnk_customer_nation
UNION ALL SELECT 'dds.lnk_supplier_nation', count(*) FROM postgresql.dds.lnk_supplier_nation
UNION ALL SELECT 'dds.lnk_order_customer', count(*) FROM postgresql.dds.lnk_order_customer
UNION ALL SELECT 'dds.lnk_part_supplier', count(*) FROM postgresql.dds.lnk_part_supplier
UNION ALL SELECT 'dds.lnk_lineitem', count(*) FROM postgresql.dds.lnk_lineitem
ORDER BY 1;

SELECT 'dds.sat_region' AS object_name, count(*) AS rows FROM postgresql.dds.sat_region
UNION ALL SELECT 'dds.sat_nation', count(*) FROM postgresql.dds.sat_nation
UNION ALL SELECT 'dds.sat_customer', count(*) FROM postgresql.dds.sat_customer
UNION ALL SELECT 'dds.sat_supplier', count(*) FROM postgresql.dds.sat_supplier
UNION ALL SELECT 'dds.sat_part', count(*) FROM postgresql.dds.sat_part
UNION ALL SELECT 'dds.sat_partsupp', count(*) FROM postgresql.dds.sat_partsupp
UNION ALL SELECT 'dds.sat_order', count(*) FROM postgresql.dds.sat_order
UNION ALL SELECT 'dds.sat_lineitem', count(*) FROM postgresql.dds.sat_lineitem
ORDER BY 1;
