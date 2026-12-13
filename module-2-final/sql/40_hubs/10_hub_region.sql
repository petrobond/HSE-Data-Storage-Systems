INSERT INTO postgresql.dds.hub_region (hk, regionkey, load_dts, record_source, run_id)
WITH ctx AS (SELECT load_dts, run_id FROM postgresql.stg.run_context),
src AS (
  SELECT lower(to_hex(sha256(to_utf8(concat(
           CAST(length(to_utf8('v1')) AS varchar), ':', 'v1',
           CAST(length(to_utf8('tpch.tiny')) AS varchar), ':', 'tpch.tiny',
           CAST(length(to_utf8('hub_region')) AS varchar), ':', 'hub_region',
           CAST(length(to_utf8(CAST(r.regionkey AS varchar))) AS varchar), ':', CAST(r.regionkey AS varchar)
         ))))) AS hk,
         r.regionkey, ctx.load_dts, ctx.run_id
  FROM postgresql.stg.region r CROSS JOIN ctx
)
SELECT s.hk, s.regionkey, s.load_dts, 'tpch.tiny.region', s.run_id
FROM src s
WHERE NOT EXISTS (SELECT 1 FROM postgresql.dds.hub_region h WHERE h.hk = s.hk);
