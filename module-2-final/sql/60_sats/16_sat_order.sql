INSERT INTO postgresql.dds.sat_order
  (parent_hk, hashdiff, orderstatus, totalprice, orderdate, orderpriority, clerk, shippriority, comment, load_dts, record_source, run_id)
WITH ctx AS (SELECT load_dts, run_id FROM postgresql.stg.run_context),
src AS (
  SELECT lower(to_hex(sha256(to_utf8(concat(
           CAST(length(to_utf8('v1')) AS varchar), ':', 'v1',
           CAST(length(to_utf8('tpch.tiny')) AS varchar), ':', 'tpch.tiny',
           CAST(length(to_utf8('hub_order')) AS varchar), ':', 'hub_order',
           CAST(length(to_utf8(CAST(o.orderkey AS varchar))) AS varchar), ':', CAST(o.orderkey AS varchar)
         ))))) AS parent_hk,
         o.orderstatus, CAST(o.totalprice AS DECIMAL(18,2)) AS totalprice, o.orderdate,
         o.orderpriority, o.clerk, o.shippriority, o.comment, ctx.load_dts, ctx.run_id
  FROM postgresql.stg.orders o CROSS JOIN ctx
),
hashed AS (
  SELECT parent_hk,
         lower(to_hex(sha256(to_utf8(concat(
           CAST(length(to_utf8('v1')) AS varchar), ':', 'v1',
           CAST(length(to_utf8('sat_order')) AS varchar), ':', 'sat_order',
           CASE WHEN orderstatus IS NULL THEN 'N;' ELSE concat(CAST(length(to_utf8(orderstatus)) AS varchar), ':', orderstatus) END,
           CAST(length(to_utf8(CAST(totalprice AS varchar))) AS varchar), ':', CAST(totalprice AS varchar),
           CAST(length(to_utf8(CAST(orderdate AS varchar))) AS varchar), ':', CAST(orderdate AS varchar),
           CASE WHEN orderpriority IS NULL THEN 'N;' ELSE concat(CAST(length(to_utf8(orderpriority)) AS varchar), ':', orderpriority) END,
           CASE WHEN clerk IS NULL THEN 'N;' ELSE concat(CAST(length(to_utf8(clerk)) AS varchar), ':', clerk) END,
           CAST(length(to_utf8(CAST(shippriority AS varchar))) AS varchar), ':', CAST(shippriority AS varchar),
           CASE WHEN comment IS NULL THEN 'N;' ELSE concat(CAST(length(to_utf8(comment)) AS varchar), ':', comment) END
         ))))) AS hashdiff,
         orderstatus, totalprice, orderdate, orderpriority, clerk, shippriority, comment, load_dts, run_id
  FROM src
),
last AS (
  SELECT parent_hk, hashdiff FROM (
    SELECT parent_hk, hashdiff, row_number() OVER (PARTITION BY parent_hk ORDER BY load_dts DESC) AS rn
    FROM postgresql.dds.sat_order
  ) WHERE rn = 1
)
SELECT h.parent_hk, h.hashdiff, h.orderstatus, h.totalprice, h.orderdate, h.orderpriority, h.clerk,
       h.shippriority, h.comment, h.load_dts, 'tpch.tiny.orders', h.run_id
FROM hashed h LEFT JOIN last l ON l.parent_hk = h.parent_hk
WHERE l.hashdiff IS NULL OR l.hashdiff <> h.hashdiff;
