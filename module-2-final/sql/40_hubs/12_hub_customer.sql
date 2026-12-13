INSERT INTO postgresql.dds.hub_customer (hk, custkey, load_dts, record_source, run_id)
WITH ctx AS (SELECT load_dts, run_id FROM postgresql.stg.run_context),
src AS (
  SELECT lower(to_hex(sha256(to_utf8(concat(
           CAST(length(to_utf8('v1')) AS varchar), ':', 'v1',
           CAST(length(to_utf8('tpch.tiny')) AS varchar), ':', 'tpch.tiny',
           CAST(length(to_utf8('hub_customer')) AS varchar), ':', 'hub_customer',
           CAST(length(to_utf8(CAST(c.custkey AS varchar))) AS varchar), ':', CAST(c.custkey AS varchar)
         ))))) AS hk,
         c.custkey, ctx.load_dts, ctx.run_id
  FROM postgresql.stg.customer c CROSS JOIN ctx
)
SELECT s.hk, s.custkey, s.load_dts, 'tpch.tiny.customer', s.run_id
FROM src s
WHERE NOT EXISTS (SELECT 1 FROM postgresql.dds.hub_customer h WHERE h.hk = s.hk);
