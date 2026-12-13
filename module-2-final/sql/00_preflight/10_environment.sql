-- Диагностика стенда. Только чтение и SET SESSION.
SET TIME ZONE 'UTC';
SELECT version() AS trino_version;
SHOW CATALOGS;
SHOW SCHEMAS FROM tpch;
SELECT 'region' AS table_name, count(*) AS rows FROM tpch.tiny.region
UNION ALL SELECT 'nation', count(*) FROM tpch.tiny.nation
UNION ALL SELECT 'customer', count(*) FROM tpch.tiny.customer
UNION ALL SELECT 'supplier', count(*) FROM tpch.tiny.supplier
UNION ALL SELECT 'part', count(*) FROM tpch.tiny.part
UNION ALL SELECT 'partsupp', count(*) FROM tpch.tiny.partsupp
UNION ALL SELECT 'orders', count(*) FROM tpch.tiny.orders
UNION ALL SELECT 'lineitem', count(*) FROM tpch.tiny.lineitem
ORDER BY 1;
