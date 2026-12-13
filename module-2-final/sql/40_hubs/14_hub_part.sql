INSERT INTO postgresql.dds.hub_part (hk, partkey, load_dts, record_source, run_id)
WITH ctx AS (SELECT load_dts, run_id FROM postgresql.stg.run_context),
src AS (
  SELECT lower(to_hex(sha256(to_utf8(concat(
           CAST(length(to_utf8('v1')) AS varchar), ':', 'v1',
           CAST(length(to_utf8('tpch.tiny')) AS varchar), ':', 'tpch.tiny',
           CAST(length(to_utf8('hub_part')) AS varchar), ':', 'hub_part',
           CAST(length(to_utf8(CAST(p.partkey AS varchar))) AS varchar), ':', CAST(p.partkey AS varchar)
         ))))) AS hk,
         p.partkey, ctx.load_dts, ctx.run_id
  FROM postgresql.stg.part p CROSS JOIN ctx
)
SELECT s.hk, s.partkey, s.load_dts, 'tpch.tiny.part', s.run_id
FROM src s
WHERE NOT EXISTS (SELECT 1 FROM postgresql.dds.hub_part h WHERE h.hk = s.hk);
