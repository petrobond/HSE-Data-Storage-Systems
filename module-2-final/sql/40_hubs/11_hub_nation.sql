INSERT INTO postgresql.dds.hub_nation (hk, nationkey, load_dts, record_source, run_id)
WITH ctx AS (SELECT load_dts, run_id FROM postgresql.stg.run_context),
src AS (
  SELECT lower(to_hex(sha256(to_utf8(concat(
           CAST(length(to_utf8('v1')) AS varchar), ':', 'v1',
           CAST(length(to_utf8('tpch.tiny')) AS varchar), ':', 'tpch.tiny',
           CAST(length(to_utf8('hub_nation')) AS varchar), ':', 'hub_nation',
           CAST(length(to_utf8(CAST(n.nationkey AS varchar))) AS varchar), ':', CAST(n.nationkey AS varchar)
         ))))) AS hk,
         n.nationkey, ctx.load_dts, ctx.run_id
  FROM postgresql.stg.nation n CROSS JOIN ctx
)
SELECT s.hk, s.nationkey, s.load_dts, 'tpch.tiny.nation', s.run_id
FROM src s
WHERE NOT EXISTS (SELECT 1 FROM postgresql.dds.hub_nation h WHERE h.hk = s.hk);
