INSERT INTO postgresql.dds.sat_lineitem
  (parent_hk, hashdiff, quantity, extendedprice, discount, tax, returnflag, linestatus,
   shipdate, commitdate, receiptdate, shipinstruct, shipmode, comment, load_dts, record_source, run_id)
WITH ctx AS (SELECT load_dts, run_id FROM postgresql.stg.run_context),
src AS (
  SELECT lower(to_hex(sha256(to_utf8(concat(
           CAST(length(to_utf8('v1')) AS varchar), ':', 'v1',
           CAST(length(to_utf8('tpch.tiny')) AS varchar), ':', 'tpch.tiny',
           CAST(length(to_utf8('lnk_lineitem')) AS varchar), ':', 'lnk_lineitem',
           CAST(length(to_utf8(CAST(l.orderkey AS varchar))) AS varchar), ':', CAST(l.orderkey AS varchar),
           CAST(length(to_utf8(CAST(l.partkey AS varchar))) AS varchar), ':', CAST(l.partkey AS varchar),
           CAST(length(to_utf8(CAST(l.suppkey AS varchar))) AS varchar), ':', CAST(l.suppkey AS varchar),
           CAST(length(to_utf8(CAST(l.linenumber AS varchar))) AS varchar), ':', CAST(l.linenumber AS varchar)
         ))))) AS parent_hk,
         CAST(l.quantity AS DECIMAL(18,2)) AS quantity,
         CAST(l.extendedprice AS DECIMAL(18,2)) AS extendedprice,
         CAST(l.discount AS DECIMAL(18,2)) AS discount,
         CAST(l.tax AS DECIMAL(18,2)) AS tax,
         l.returnflag, l.linestatus, l.shipdate, l.commitdate, l.receiptdate,
         l.shipinstruct, l.shipmode, l.comment, ctx.load_dts, ctx.run_id
  FROM postgresql.stg.lineitem l CROSS JOIN ctx
),
hashed AS (
  SELECT parent_hk,
         lower(to_hex(sha256(to_utf8(concat(
           CAST(length(to_utf8('v1')) AS varchar), ':', 'v1',
           CAST(length(to_utf8('sat_lineitem')) AS varchar), ':', 'sat_lineitem',
           CAST(length(to_utf8(CAST(quantity AS varchar))) AS varchar), ':', CAST(quantity AS varchar),
           CAST(length(to_utf8(CAST(extendedprice AS varchar))) AS varchar), ':', CAST(extendedprice AS varchar),
           CAST(length(to_utf8(CAST(discount AS varchar))) AS varchar), ':', CAST(discount AS varchar),
           CAST(length(to_utf8(CAST(tax AS varchar))) AS varchar), ':', CAST(tax AS varchar),
           CASE WHEN returnflag IS NULL THEN 'N;' ELSE concat(CAST(length(to_utf8(returnflag)) AS varchar), ':', returnflag) END,
           CASE WHEN linestatus IS NULL THEN 'N;' ELSE concat(CAST(length(to_utf8(linestatus)) AS varchar), ':', linestatus) END,
           CAST(length(to_utf8(CAST(shipdate AS varchar))) AS varchar), ':', CAST(shipdate AS varchar),
           CAST(length(to_utf8(CAST(commitdate AS varchar))) AS varchar), ':', CAST(commitdate AS varchar),
           CAST(length(to_utf8(CAST(receiptdate AS varchar))) AS varchar), ':', CAST(receiptdate AS varchar),
           CASE WHEN shipinstruct IS NULL THEN 'N;' ELSE concat(CAST(length(to_utf8(shipinstruct)) AS varchar), ':', shipinstruct) END,
           CASE WHEN shipmode IS NULL THEN 'N;' ELSE concat(CAST(length(to_utf8(shipmode)) AS varchar), ':', shipmode) END,
           CASE WHEN comment IS NULL THEN 'N;' ELSE concat(CAST(length(to_utf8(comment)) AS varchar), ':', comment) END
         ))))) AS hashdiff,
         quantity, extendedprice, discount, tax, returnflag, linestatus, shipdate, commitdate,
         receiptdate, shipinstruct, shipmode, comment, load_dts, run_id
  FROM src
),
last AS (
  SELECT parent_hk, hashdiff FROM (
    SELECT parent_hk, hashdiff, row_number() OVER (PARTITION BY parent_hk ORDER BY load_dts DESC) AS rn
    FROM postgresql.dds.sat_lineitem
  ) WHERE rn = 1
)
SELECT h.parent_hk, h.hashdiff, h.quantity, h.extendedprice, h.discount, h.tax, h.returnflag, h.linestatus,
       h.shipdate, h.commitdate, h.receiptdate, h.shipinstruct, h.shipmode, h.comment,
       h.load_dts, 'tpch.tiny.lineitem', h.run_id
FROM hashed h LEFT JOIN last l ON l.parent_hk = h.parent_hk
WHERE l.hashdiff IS NULL OR l.hashdiff <> h.hashdiff;
