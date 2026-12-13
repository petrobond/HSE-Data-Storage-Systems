-- Проверки входа. Все нарушения сначала попадают в audit.rejects,
-- затем guard останавливает пакет до первой записи DDS.
-- 1. NULL в ключах.
INSERT INTO postgresql.audit.rejects
SELECT rc.run_id, 'STAGING_VALIDATION', 'region', COALESCE(CAST(r.regionkey AS varchar), 'NULL'),
       'NULL in key', current_timestamp(6)
FROM postgresql.stg.region r CROSS JOIN postgresql.stg.run_context rc
WHERE r.regionkey IS NULL;

INSERT INTO postgresql.audit.rejects
SELECT rc.run_id, 'STAGING_VALIDATION', 'nation',
       concat(COALESCE(CAST(n.nationkey AS varchar), 'NULL'), ',', COALESCE(CAST(n.regionkey AS varchar), 'NULL')),
       'NULL in key', current_timestamp(6)
FROM postgresql.stg.nation n CROSS JOIN postgresql.stg.run_context rc
WHERE n.nationkey IS NULL OR n.regionkey IS NULL;

INSERT INTO postgresql.audit.rejects
SELECT rc.run_id, 'STAGING_VALIDATION', 'customer',
       concat(COALESCE(CAST(c.custkey AS varchar), 'NULL'), ',', COALESCE(CAST(c.nationkey AS varchar), 'NULL')),
       'NULL in key', current_timestamp(6)
FROM postgresql.stg.customer c CROSS JOIN postgresql.stg.run_context rc
WHERE c.custkey IS NULL OR c.nationkey IS NULL;

INSERT INTO postgresql.audit.rejects
SELECT rc.run_id, 'STAGING_VALIDATION', 'supplier',
       concat(COALESCE(CAST(s.suppkey AS varchar), 'NULL'), ',', COALESCE(CAST(s.nationkey AS varchar), 'NULL')),
       'NULL in key', current_timestamp(6)
FROM postgresql.stg.supplier s CROSS JOIN postgresql.stg.run_context rc
WHERE s.suppkey IS NULL OR s.nationkey IS NULL;

INSERT INTO postgresql.audit.rejects
SELECT rc.run_id, 'STAGING_VALIDATION', 'part', COALESCE(CAST(p.partkey AS varchar), 'NULL'),
       'NULL in key', current_timestamp(6)
FROM postgresql.stg.part p CROSS JOIN postgresql.stg.run_context rc
WHERE p.partkey IS NULL;

INSERT INTO postgresql.audit.rejects
SELECT rc.run_id, 'STAGING_VALIDATION', 'partsupp',
       concat(COALESCE(CAST(ps.partkey AS varchar), 'NULL'), ',', COALESCE(CAST(ps.suppkey AS varchar), 'NULL')),
       'NULL in key', current_timestamp(6)
FROM postgresql.stg.partsupp ps CROSS JOIN postgresql.stg.run_context rc
WHERE ps.partkey IS NULL OR ps.suppkey IS NULL;

INSERT INTO postgresql.audit.rejects
SELECT rc.run_id, 'STAGING_VALIDATION', 'orders',
       concat(COALESCE(CAST(o.orderkey AS varchar), 'NULL'), ',', COALESCE(CAST(o.custkey AS varchar), 'NULL')),
       'NULL in key', current_timestamp(6)
FROM postgresql.stg.orders o CROSS JOIN postgresql.stg.run_context rc
WHERE o.orderkey IS NULL OR o.custkey IS NULL;

INSERT INTO postgresql.audit.rejects
SELECT rc.run_id, 'STAGING_VALIDATION', 'lineitem',
       concat(COALESCE(CAST(l.orderkey AS varchar), 'NULL'), ',', COALESCE(CAST(l.partkey AS varchar), 'NULL'),
              ',', COALESCE(CAST(l.suppkey AS varchar), 'NULL'), ',', COALESCE(CAST(l.linenumber AS varchar), 'NULL')),
       'NULL in key', current_timestamp(6)
FROM postgresql.stg.lineitem l CROSS JOIN postgresql.stg.run_context rc
WHERE l.orderkey IS NULL OR l.partkey IS NULL OR l.suppkey IS NULL OR l.linenumber IS NULL;
-- 2. Дубли бизнес-ключей.
INSERT INTO postgresql.audit.rejects
SELECT rc.run_id, 'STAGING_VALIDATION', 'region', CAST(d.regionkey AS varchar),
       'duplicate business key', current_timestamp(6)
FROM (SELECT regionkey FROM postgresql.stg.region GROUP BY regionkey HAVING count(*) > 1) d
CROSS JOIN postgresql.stg.run_context rc;

INSERT INTO postgresql.audit.rejects
SELECT rc.run_id, 'STAGING_VALIDATION', 'nation', CAST(d.nationkey AS varchar),
       'duplicate business key', current_timestamp(6)
FROM (SELECT nationkey FROM postgresql.stg.nation GROUP BY nationkey HAVING count(*) > 1) d
CROSS JOIN postgresql.stg.run_context rc;

INSERT INTO postgresql.audit.rejects
SELECT rc.run_id, 'STAGING_VALIDATION', 'customer', CAST(d.custkey AS varchar),
       'duplicate business key', current_timestamp(6)
FROM (SELECT custkey FROM postgresql.stg.customer GROUP BY custkey HAVING count(*) > 1) d
CROSS JOIN postgresql.stg.run_context rc;

INSERT INTO postgresql.audit.rejects
SELECT rc.run_id, 'STAGING_VALIDATION', 'supplier', CAST(d.suppkey AS varchar),
       'duplicate business key', current_timestamp(6)
FROM (SELECT suppkey FROM postgresql.stg.supplier GROUP BY suppkey HAVING count(*) > 1) d
CROSS JOIN postgresql.stg.run_context rc;

INSERT INTO postgresql.audit.rejects
SELECT rc.run_id, 'STAGING_VALIDATION', 'part', CAST(d.partkey AS varchar),
       'duplicate business key', current_timestamp(6)
FROM (SELECT partkey FROM postgresql.stg.part GROUP BY partkey HAVING count(*) > 1) d
CROSS JOIN postgresql.stg.run_context rc;

INSERT INTO postgresql.audit.rejects
SELECT rc.run_id, 'STAGING_VALIDATION', 'partsupp',
       concat(CAST(d.partkey AS varchar), ',', CAST(d.suppkey AS varchar)),
       'duplicate business key', current_timestamp(6)
FROM (SELECT partkey, suppkey FROM postgresql.stg.partsupp
      GROUP BY partkey, suppkey HAVING count(*) > 1) d
CROSS JOIN postgresql.stg.run_context rc;

INSERT INTO postgresql.audit.rejects
SELECT rc.run_id, 'STAGING_VALIDATION', 'orders', CAST(d.orderkey AS varchar),
       'duplicate business key', current_timestamp(6)
FROM (SELECT orderkey FROM postgresql.stg.orders GROUP BY orderkey HAVING count(*) > 1) d
CROSS JOIN postgresql.stg.run_context rc;

INSERT INTO postgresql.audit.rejects
SELECT rc.run_id, 'STAGING_VALIDATION', 'lineitem',
       concat(CAST(d.orderkey AS varchar), ',', CAST(d.linenumber AS varchar)),
       'duplicate business key', current_timestamp(6)
FROM (SELECT orderkey, linenumber FROM postgresql.stg.lineitem
      GROUP BY orderkey, linenumber HAVING count(*) > 1) d
CROSS JOIN postgresql.stg.run_context rc;
-- 3. Коллизии hk: одинаковый хеш у разных наборов идентификаторов.
INSERT INTO postgresql.audit.rejects
SELECT rc.run_id, 'STAGING_VALIDATION', 'region', CAST(min(d.regionkey) AS varchar),
       'hash collision', current_timestamp(6)
FROM (
  SELECT regionkey,
         lower(to_hex(sha256(to_utf8(concat(
           CAST(length(to_utf8('v1')) AS varchar), ':', 'v1',
           CAST(length(to_utf8('tpch.tiny')) AS varchar), ':', 'tpch.tiny',
           CAST(length(to_utf8('hub_region')) AS varchar), ':', 'hub_region',
           CAST(length(to_utf8(CAST(regionkey AS varchar))) AS varchar), ':', CAST(regionkey AS varchar)
         ))))) AS hk
  FROM postgresql.stg.region WHERE regionkey IS NOT NULL
) d CROSS JOIN postgresql.stg.run_context rc
GROUP BY rc.run_id, d.hk HAVING count(*) > 1;

INSERT INTO postgresql.audit.rejects
SELECT rc.run_id, 'STAGING_VALIDATION', 'nation', CAST(min(d.nationkey) AS varchar),
       'hash collision', current_timestamp(6)
FROM (
  SELECT nationkey,
         lower(to_hex(sha256(to_utf8(concat(
           CAST(length(to_utf8('v1')) AS varchar), ':', 'v1',
           CAST(length(to_utf8('tpch.tiny')) AS varchar), ':', 'tpch.tiny',
           CAST(length(to_utf8('hub_nation')) AS varchar), ':', 'hub_nation',
           CAST(length(to_utf8(CAST(nationkey AS varchar))) AS varchar), ':', CAST(nationkey AS varchar)
         ))))) AS hk
  FROM postgresql.stg.nation WHERE nationkey IS NOT NULL
) d CROSS JOIN postgresql.stg.run_context rc
GROUP BY rc.run_id, d.hk HAVING count(*) > 1;

INSERT INTO postgresql.audit.rejects
SELECT rc.run_id, 'STAGING_VALIDATION', 'customer', CAST(min(d.custkey) AS varchar),
       'hash collision', current_timestamp(6)
FROM (
  SELECT custkey,
         lower(to_hex(sha256(to_utf8(concat(
           CAST(length(to_utf8('v1')) AS varchar), ':', 'v1',
           CAST(length(to_utf8('tpch.tiny')) AS varchar), ':', 'tpch.tiny',
           CAST(length(to_utf8('hub_customer')) AS varchar), ':', 'hub_customer',
           CAST(length(to_utf8(CAST(custkey AS varchar))) AS varchar), ':', CAST(custkey AS varchar)
         ))))) AS hk
  FROM postgresql.stg.customer WHERE custkey IS NOT NULL
) d CROSS JOIN postgresql.stg.run_context rc
GROUP BY rc.run_id, d.hk HAVING count(*) > 1;

INSERT INTO postgresql.audit.rejects
SELECT rc.run_id, 'STAGING_VALIDATION', 'supplier', CAST(min(d.suppkey) AS varchar),
       'hash collision', current_timestamp(6)
FROM (
  SELECT suppkey,
         lower(to_hex(sha256(to_utf8(concat(
           CAST(length(to_utf8('v1')) AS varchar), ':', 'v1',
           CAST(length(to_utf8('tpch.tiny')) AS varchar), ':', 'tpch.tiny',
           CAST(length(to_utf8('hub_supplier')) AS varchar), ':', 'hub_supplier',
           CAST(length(to_utf8(CAST(suppkey AS varchar))) AS varchar), ':', CAST(suppkey AS varchar)
         ))))) AS hk
  FROM postgresql.stg.supplier WHERE suppkey IS NOT NULL
) d CROSS JOIN postgresql.stg.run_context rc
GROUP BY rc.run_id, d.hk HAVING count(*) > 1;

INSERT INTO postgresql.audit.rejects
SELECT rc.run_id, 'STAGING_VALIDATION', 'part', CAST(min(d.partkey) AS varchar),
       'hash collision', current_timestamp(6)
FROM (
  SELECT partkey,
         lower(to_hex(sha256(to_utf8(concat(
           CAST(length(to_utf8('v1')) AS varchar), ':', 'v1',
           CAST(length(to_utf8('tpch.tiny')) AS varchar), ':', 'tpch.tiny',
           CAST(length(to_utf8('hub_part')) AS varchar), ':', 'hub_part',
           CAST(length(to_utf8(CAST(partkey AS varchar))) AS varchar), ':', CAST(partkey AS varchar)
         ))))) AS hk
  FROM postgresql.stg.part WHERE partkey IS NOT NULL
) d CROSS JOIN postgresql.stg.run_context rc
GROUP BY rc.run_id, d.hk HAVING count(*) > 1;

INSERT INTO postgresql.audit.rejects
SELECT rc.run_id, 'STAGING_VALIDATION', 'orders', CAST(min(d.orderkey) AS varchar),
       'hash collision', current_timestamp(6)
FROM (
  SELECT orderkey,
         lower(to_hex(sha256(to_utf8(concat(
           CAST(length(to_utf8('v1')) AS varchar), ':', 'v1',
           CAST(length(to_utf8('tpch.tiny')) AS varchar), ':', 'tpch.tiny',
           CAST(length(to_utf8('hub_order')) AS varchar), ':', 'hub_order',
           CAST(length(to_utf8(CAST(orderkey AS varchar))) AS varchar), ':', CAST(orderkey AS varchar)
         ))))) AS hk
  FROM postgresql.stg.orders WHERE orderkey IS NOT NULL
) d CROSS JOIN postgresql.stg.run_context rc
GROUP BY rc.run_id, d.hk HAVING count(*) > 1;
INSERT INTO postgresql.audit.rejects
SELECT rc.run_id, 'STAGING_VALIDATION', 'partsupp',
       concat(CAST(min(d.partkey) AS varchar), ',', CAST(min(d.suppkey) AS varchar)),
       'hash collision', current_timestamp(6)
FROM (
  SELECT partkey, suppkey,
         lower(to_hex(sha256(to_utf8(concat(
           CAST(length(to_utf8('v1')) AS varchar), ':', 'v1',
           CAST(length(to_utf8('tpch.tiny')) AS varchar), ':', 'tpch.tiny',
           CAST(length(to_utf8('lnk_part_supplier')) AS varchar), ':', 'lnk_part_supplier',
           CAST(length(to_utf8(CAST(partkey AS varchar))) AS varchar), ':', CAST(partkey AS varchar),
           CAST(length(to_utf8(CAST(suppkey AS varchar))) AS varchar), ':', CAST(suppkey AS varchar)
         ))))) AS hk
  FROM postgresql.stg.partsupp WHERE partkey IS NOT NULL AND suppkey IS NOT NULL
) d CROSS JOIN postgresql.stg.run_context rc
GROUP BY rc.run_id, d.hk HAVING count(*) > 1;

INSERT INTO postgresql.audit.rejects
SELECT rc.run_id, 'STAGING_VALIDATION', 'lineitem',
       concat(CAST(min(d.orderkey) AS varchar), ',', CAST(min(d.linenumber) AS varchar)),
       'hash collision', current_timestamp(6)
FROM (
  SELECT orderkey, partkey, suppkey, linenumber,
         lower(to_hex(sha256(to_utf8(concat(
           CAST(length(to_utf8('v1')) AS varchar), ':', 'v1',
           CAST(length(to_utf8('tpch.tiny')) AS varchar), ':', 'tpch.tiny',
           CAST(length(to_utf8('lnk_lineitem')) AS varchar), ':', 'lnk_lineitem',
           CAST(length(to_utf8(CAST(orderkey AS varchar))) AS varchar), ':', CAST(orderkey AS varchar),
           CAST(length(to_utf8(CAST(partkey AS varchar))) AS varchar), ':', CAST(partkey AS varchar),
           CAST(length(to_utf8(CAST(suppkey AS varchar))) AS varchar), ':', CAST(suppkey AS varchar),
           CAST(length(to_utf8(CAST(linenumber AS varchar))) AS varchar), ':', CAST(linenumber AS varchar)
         ))))) AS hk
  FROM postgresql.stg.lineitem
  WHERE orderkey IS NOT NULL AND partkey IS NOT NULL AND suppkey IS NOT NULL AND linenumber IS NOT NULL
) d CROSS JOIN postgresql.stg.run_context rc
GROUP BY rc.run_id, d.hk HAVING count(*) > 1;
-- 4. Ссылочная целостность TPC-H 1.4.2.3.
INSERT INTO postgresql.audit.rejects
SELECT rc.run_id, 'STAGING_VALIDATION', 'lineitem',
       concat(CAST(l.orderkey AS varchar), ',', CAST(l.linenumber AS varchar)),
       'orderkey not in orders', current_timestamp(6)
FROM postgresql.stg.lineitem l CROSS JOIN postgresql.stg.run_context rc
WHERE NOT EXISTS (SELECT 1 FROM postgresql.stg.orders o WHERE o.orderkey = l.orderkey);

INSERT INTO postgresql.audit.rejects
SELECT rc.run_id, 'STAGING_VALIDATION', 'lineitem',
       concat(CAST(l.orderkey AS varchar), ',', CAST(l.linenumber AS varchar)),
       'partkey not in part', current_timestamp(6)
FROM postgresql.stg.lineitem l CROSS JOIN postgresql.stg.run_context rc
WHERE NOT EXISTS (SELECT 1 FROM postgresql.stg.part p WHERE p.partkey = l.partkey);

INSERT INTO postgresql.audit.rejects
SELECT rc.run_id, 'STAGING_VALIDATION', 'lineitem',
       concat(CAST(l.orderkey AS varchar), ',', CAST(l.linenumber AS varchar)),
       'suppkey not in supplier', current_timestamp(6)
FROM postgresql.stg.lineitem l CROSS JOIN postgresql.stg.run_context rc
WHERE NOT EXISTS (SELECT 1 FROM postgresql.stg.supplier s WHERE s.suppkey = l.suppkey);

INSERT INTO postgresql.audit.rejects
SELECT rc.run_id, 'STAGING_VALIDATION', 'lineitem',
       concat(CAST(l.orderkey AS varchar), ',', CAST(l.linenumber AS varchar)),
       'partkey,suppkey not in partsupp', current_timestamp(6)
FROM postgresql.stg.lineitem l CROSS JOIN postgresql.stg.run_context rc
WHERE NOT EXISTS (
  SELECT 1 FROM postgresql.stg.partsupp ps
  WHERE ps.partkey = l.partkey AND ps.suppkey = l.suppkey
);

INSERT INTO postgresql.audit.rejects
SELECT rc.run_id, 'STAGING_VALIDATION', 'partsupp',
       concat(CAST(ps.partkey AS varchar), ',', CAST(ps.suppkey AS varchar)),
       'partkey not in part', current_timestamp(6)
FROM postgresql.stg.partsupp ps CROSS JOIN postgresql.stg.run_context rc
WHERE NOT EXISTS (SELECT 1 FROM postgresql.stg.part p WHERE p.partkey = ps.partkey);

INSERT INTO postgresql.audit.rejects
SELECT rc.run_id, 'STAGING_VALIDATION', 'partsupp',
       concat(CAST(ps.partkey AS varchar), ',', CAST(ps.suppkey AS varchar)),
       'suppkey not in supplier', current_timestamp(6)
FROM postgresql.stg.partsupp ps CROSS JOIN postgresql.stg.run_context rc
WHERE NOT EXISTS (SELECT 1 FROM postgresql.stg.supplier s WHERE s.suppkey = ps.suppkey);

INSERT INTO postgresql.audit.rejects
SELECT rc.run_id, 'STAGING_VALIDATION', 'orders', CAST(o.orderkey AS varchar),
       'custkey not in customer', current_timestamp(6)
FROM postgresql.stg.orders o CROSS JOIN postgresql.stg.run_context rc
WHERE NOT EXISTS (SELECT 1 FROM postgresql.stg.customer c WHERE c.custkey = o.custkey);

INSERT INTO postgresql.audit.rejects
SELECT rc.run_id, 'STAGING_VALIDATION', 'customer', CAST(c.custkey AS varchar),
       'nationkey not in nation', current_timestamp(6)
FROM postgresql.stg.customer c CROSS JOIN postgresql.stg.run_context rc
WHERE NOT EXISTS (SELECT 1 FROM postgresql.stg.nation n WHERE n.nationkey = c.nationkey);

INSERT INTO postgresql.audit.rejects
SELECT rc.run_id, 'STAGING_VALIDATION', 'supplier', CAST(s.suppkey AS varchar),
       'nationkey not in nation', current_timestamp(6)
FROM postgresql.stg.supplier s CROSS JOIN postgresql.stg.run_context rc
WHERE NOT EXISTS (SELECT 1 FROM postgresql.stg.nation n WHERE n.nationkey = s.nationkey);

INSERT INTO postgresql.audit.rejects
SELECT rc.run_id, 'STAGING_VALIDATION', 'nation', CAST(n.nationkey AS varchar),
       'regionkey not in region', current_timestamp(6)
FROM postgresql.stg.nation n CROSS JOIN postgresql.stg.run_context rc
WHERE NOT EXISTS (SELECT 1 FROM postgresql.stg.region r WHERE r.regionkey = n.regionkey);
-- 5. Диапазоны и сохранение значимых знаков DOUBLE -> DECIMAL(18,2).
INSERT INTO postgresql.audit.rejects
SELECT rc.run_id, 'STAGING_VALIDATION', 'orders', CAST(o.orderkey AS varchar),
       'numeric range/precision', current_timestamp(6)
FROM postgresql.stg.orders o CROSS JOIN postgresql.stg.run_context rc
WHERE o.totalprice IS NULL
   OR TRY_CAST(o.totalprice AS DECIMAL(18,2)) IS NULL
   OR o.totalprice < 0 OR o.totalprice > 1000000000000000
   OR abs(CAST(CAST(o.totalprice AS DECIMAL(18,2)) AS DOUBLE) - o.totalprice)
      > 1e-9 * greatest(1.0, abs(o.totalprice));

INSERT INTO postgresql.audit.rejects
SELECT rc.run_id, 'STAGING_VALIDATION', 'lineitem',
       concat(CAST(l.orderkey AS varchar), ',', CAST(l.linenumber AS varchar)),
       'numeric range/precision', current_timestamp(6)
FROM postgresql.stg.lineitem l CROSS JOIN postgresql.stg.run_context rc
WHERE l.quantity IS NULL OR l.extendedprice IS NULL OR l.discount IS NULL OR l.tax IS NULL
   OR TRY_CAST(l.quantity AS DECIMAL(18,2)) IS NULL
   OR TRY_CAST(l.extendedprice AS DECIMAL(18,2)) IS NULL
   OR TRY_CAST(l.discount AS DECIMAL(18,2)) IS NULL
   OR TRY_CAST(l.tax AS DECIMAL(18,2)) IS NULL
   OR l.quantity < 1 OR l.quantity > 50
   OR l.discount < 0 OR l.discount > 0.10
   OR l.tax < 0 OR l.tax > 0.08
   OR l.extendedprice < 0 OR l.extendedprice > 1000000000000000
   OR abs(CAST(CAST(l.quantity AS DECIMAL(18,2)) AS DOUBLE) - l.quantity)
      > 1e-9 * greatest(1.0, abs(l.quantity))
   OR abs(CAST(CAST(l.extendedprice AS DECIMAL(18,2)) AS DOUBLE) - l.extendedprice)
      > 1e-9 * greatest(1.0, abs(l.extendedprice))
   OR abs(CAST(CAST(l.discount AS DECIMAL(18,2)) AS DOUBLE) - l.discount)
      > 1e-9 * greatest(1.0, abs(l.discount))
   OR abs(CAST(CAST(l.tax AS DECIMAL(18,2)) AS DOUBLE) - l.tax)
      > 1e-9 * greatest(1.0, abs(l.tax));

INSERT INTO postgresql.audit.rejects
SELECT rc.run_id, 'STAGING_VALIDATION', 'partsupp',
       concat(CAST(ps.partkey AS varchar), ',', CAST(ps.suppkey AS varchar)),
       'numeric range/precision', current_timestamp(6)
FROM postgresql.stg.partsupp ps CROSS JOIN postgresql.stg.run_context rc
WHERE ps.availqty IS NULL OR ps.supplycost IS NULL
   OR ps.availqty < 0 OR ps.availqty > 9999
   OR TRY_CAST(ps.supplycost AS DECIMAL(18,2)) IS NULL
   OR ps.supplycost < 0 OR ps.supplycost > 1000000000000000
   OR abs(CAST(CAST(ps.supplycost AS DECIMAL(18,2)) AS DOUBLE) - ps.supplycost)
      > 1e-9 * greatest(1.0, abs(ps.supplycost));

INSERT INTO postgresql.audit.rejects
SELECT rc.run_id, 'STAGING_VALIDATION', 'part', CAST(p.partkey AS varchar),
       'numeric range/precision', current_timestamp(6)
FROM postgresql.stg.part p CROSS JOIN postgresql.stg.run_context rc
WHERE p.size IS NULL OR p.retailprice IS NULL
   OR p.size < 1 OR p.size > 50
   OR TRY_CAST(p.retailprice AS DECIMAL(18,2)) IS NULL
   OR p.retailprice < 0 OR p.retailprice > 1000000000000000
   OR abs(CAST(CAST(p.retailprice AS DECIMAL(18,2)) AS DOUBLE) - p.retailprice)
      > 1e-9 * greatest(1.0, abs(p.retailprice));

INSERT INTO postgresql.audit.rejects
SELECT rc.run_id, 'STAGING_VALIDATION', 'customer', CAST(c.custkey AS varchar),
       'numeric range/precision', current_timestamp(6)
FROM postgresql.stg.customer c CROSS JOIN postgresql.stg.run_context rc
WHERE c.acctbal IS NULL
   OR TRY_CAST(c.acctbal AS DECIMAL(18,2)) IS NULL
   OR c.acctbal < -999999.99 OR c.acctbal > 9999999.99
   OR abs(CAST(CAST(c.acctbal AS DECIMAL(18,2)) AS DOUBLE) - c.acctbal)
      > 1e-9 * greatest(1.0, abs(c.acctbal));

INSERT INTO postgresql.audit.rejects
SELECT rc.run_id, 'STAGING_VALIDATION', 'supplier', CAST(s.suppkey AS varchar),
       'numeric range/precision', current_timestamp(6)
FROM postgresql.stg.supplier s CROSS JOIN postgresql.stg.run_context rc
WHERE s.acctbal IS NULL
   OR TRY_CAST(s.acctbal AS DECIMAL(18,2)) IS NULL
   OR s.acctbal < -999999.99 OR s.acctbal > 9999999.99
   OR abs(CAST(CAST(s.acctbal AS DECIMAL(18,2)) AS DOUBLE) - s.acctbal)
      > 1e-9 * greatest(1.0, abs(s.acctbal));
-- 6. Конфликт с накопленной DDS: у существующей позиции сменилась пара.
INSERT INTO postgresql.audit.rejects
SELECT rc.run_id, 'STAGING_VALIDATION', 'lineitem',
       concat(CAST(s.orderkey AS varchar), ',', CAST(s.linenumber AS varchar)),
       'conflicting part_supplier pair', current_timestamp(6)
FROM (
  SELECT l.orderkey, l.linenumber,
         lower(to_hex(sha256(to_utf8(concat(
           CAST(length(to_utf8('v1')) AS varchar), ':', 'v1',
           CAST(length(to_utf8('tpch.tiny')) AS varchar), ':', 'tpch.tiny',
           CAST(length(to_utf8('hub_order')) AS varchar), ':', 'hub_order',
           CAST(length(to_utf8(CAST(l.orderkey AS varchar))) AS varchar), ':', CAST(l.orderkey AS varchar)
         ))))) AS order_hk,
         lower(to_hex(sha256(to_utf8(concat(
           CAST(length(to_utf8('v1')) AS varchar), ':', 'v1',
           CAST(length(to_utf8('tpch.tiny')) AS varchar), ':', 'tpch.tiny',
           CAST(length(to_utf8('hub_part')) AS varchar), ':', 'hub_part',
           CAST(length(to_utf8(CAST(l.partkey AS varchar))) AS varchar), ':', CAST(l.partkey AS varchar)
         ))))) AS part_hk,
         lower(to_hex(sha256(to_utf8(concat(
           CAST(length(to_utf8('v1')) AS varchar), ':', 'v1',
           CAST(length(to_utf8('tpch.tiny')) AS varchar), ':', 'tpch.tiny',
           CAST(length(to_utf8('hub_supplier')) AS varchar), ':', 'hub_supplier',
           CAST(length(to_utf8(CAST(l.suppkey AS varchar))) AS varchar), ':', CAST(l.suppkey AS varchar)
         ))))) AS supplier_hk
  FROM postgresql.stg.lineitem l
) s
JOIN postgresql.dds.lnk_lineitem x
  ON x.order_hk = s.order_hk AND x.linenumber = s.linenumber
CROSS JOIN postgresql.stg.run_context rc
WHERE x.part_hk <> s.part_hk OR x.supplier_hk <> s.supplier_hk;

-- 7. Остановка до DDS, если есть хотя бы одна причина отказа.
SELECT CAST(MIN(CASE WHEN cnt = 0 THEN '1' ELSE 'STAGING VALIDATION FAILED' END) AS BIGINT)
FROM (
  SELECT count(*) AS cnt
  FROM postgresql.audit.rejects
  WHERE run_id = (SELECT run_id FROM postgresql.stg.run_context)
) t;

INSERT INTO postgresql.audit.run_events
SELECT rc.run_id, 'STAGING_VALIDATED', 'stg', NULL, NULL,
       (SELECT count(*) FROM postgresql.audit.rejects WHERE run_id = rc.run_id),
       current_timestamp(6), NULL, rc.load_mode, rc.batch_date
FROM postgresql.stg.run_context rc;






