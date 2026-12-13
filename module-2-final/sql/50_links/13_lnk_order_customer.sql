INSERT INTO postgresql.dds.lnk_order_customer (hk, order_hk, customer_hk, load_dts, record_source, run_id)
WITH ctx AS (SELECT load_dts, run_id FROM postgresql.stg.run_context),
src AS (
  SELECT lower(to_hex(sha256(to_utf8(concat(
           CAST(length(to_utf8('v1')) AS varchar), ':', 'v1',
           CAST(length(to_utf8('tpch.tiny')) AS varchar), ':', 'tpch.tiny',
           CAST(length(to_utf8('lnk_order_customer')) AS varchar), ':', 'lnk_order_customer',
           CAST(length(to_utf8(CAST(o.orderkey AS varchar))) AS varchar), ':', CAST(o.orderkey AS varchar),
           CAST(length(to_utf8(CAST(o.custkey AS varchar))) AS varchar), ':', CAST(o.custkey AS varchar)
         ))))) AS hk,
         lower(to_hex(sha256(to_utf8(concat(
           CAST(length(to_utf8('v1')) AS varchar), ':', 'v1',
           CAST(length(to_utf8('tpch.tiny')) AS varchar), ':', 'tpch.tiny',
           CAST(length(to_utf8('hub_order')) AS varchar), ':', 'hub_order',
           CAST(length(to_utf8(CAST(o.orderkey AS varchar))) AS varchar), ':', CAST(o.orderkey AS varchar)
         ))))) AS order_hk,
         lower(to_hex(sha256(to_utf8(concat(
           CAST(length(to_utf8('v1')) AS varchar), ':', 'v1',
           CAST(length(to_utf8('tpch.tiny')) AS varchar), ':', 'tpch.tiny',
           CAST(length(to_utf8('hub_customer')) AS varchar), ':', 'hub_customer',
           CAST(length(to_utf8(CAST(o.custkey AS varchar))) AS varchar), ':', CAST(o.custkey AS varchar)
         ))))) AS customer_hk,
         ctx.load_dts, ctx.run_id
  FROM postgresql.stg.orders o CROSS JOIN ctx
)
SELECT s.hk, s.order_hk, s.customer_hk, s.load_dts, 'tpch.tiny.orders', s.run_id
FROM src s
WHERE NOT EXISTS (SELECT 1 FROM postgresql.dds.lnk_order_customer l WHERE l.hk = s.hk);
