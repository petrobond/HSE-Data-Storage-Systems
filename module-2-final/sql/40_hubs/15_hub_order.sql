INSERT INTO postgresql.dds.hub_order (hk, orderkey, load_dts, record_source, run_id)
WITH ctx AS (SELECT load_dts, run_id FROM postgresql.stg.run_context),
src AS (
  SELECT lower(to_hex(sha256(to_utf8(concat(
           CAST(length(to_utf8('v1')) AS varchar), ':', 'v1',
           CAST(length(to_utf8('tpch.tiny')) AS varchar), ':', 'tpch.tiny',
           CAST(length(to_utf8('hub_order')) AS varchar), ':', 'hub_order',
           CAST(length(to_utf8(CAST(o.orderkey AS varchar))) AS varchar), ':', CAST(o.orderkey AS varchar)
         ))))) AS hk,
         o.orderkey, ctx.load_dts, ctx.run_id
  FROM postgresql.stg.orders o CROSS JOIN ctx
)
SELECT s.hk, s.orderkey, s.load_dts, 'tpch.tiny.orders', s.run_id
FROM src s
WHERE NOT EXISTS (SELECT 1 FROM postgresql.dds.hub_order h WHERE h.hk = s.hk);
