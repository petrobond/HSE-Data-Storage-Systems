INSERT INTO postgresql.dds.hub_supplier (hk, suppkey, load_dts, record_source, run_id)
WITH ctx AS (SELECT load_dts, run_id FROM postgresql.stg.run_context),
src AS (
  SELECT lower(to_hex(sha256(to_utf8(concat(
           CAST(length(to_utf8('v1')) AS varchar), ':', 'v1',
           CAST(length(to_utf8('tpch.tiny')) AS varchar), ':', 'tpch.tiny',
           CAST(length(to_utf8('hub_supplier')) AS varchar), ':', 'hub_supplier',
           CAST(length(to_utf8(CAST(s.suppkey AS varchar))) AS varchar), ':', CAST(s.suppkey AS varchar)
         ))))) AS hk,
         s.suppkey, ctx.load_dts, ctx.run_id
  FROM postgresql.stg.supplier s CROSS JOIN ctx
)
SELECT s.hk, s.suppkey, s.load_dts, 'tpch.tiny.supplier', s.run_id
FROM src s
WHERE NOT EXISTS (SELECT 1 FROM postgresql.dds.hub_supplier h WHERE h.hk = s.hk);
