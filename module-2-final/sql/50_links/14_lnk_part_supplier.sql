INSERT INTO postgresql.dds.lnk_part_supplier (hk, part_hk, supplier_hk, load_dts, record_source, run_id)
WITH ctx AS (SELECT load_dts, run_id FROM postgresql.stg.run_context),
src AS (
  SELECT lower(to_hex(sha256(to_utf8(concat(
           CAST(length(to_utf8('v1')) AS varchar), ':', 'v1',
           CAST(length(to_utf8('tpch.tiny')) AS varchar), ':', 'tpch.tiny',
           CAST(length(to_utf8('lnk_part_supplier')) AS varchar), ':', 'lnk_part_supplier',
           CAST(length(to_utf8(CAST(ps.partkey AS varchar))) AS varchar), ':', CAST(ps.partkey AS varchar),
           CAST(length(to_utf8(CAST(ps.suppkey AS varchar))) AS varchar), ':', CAST(ps.suppkey AS varchar)
         ))))) AS hk,
         lower(to_hex(sha256(to_utf8(concat(
           CAST(length(to_utf8('v1')) AS varchar), ':', 'v1',
           CAST(length(to_utf8('tpch.tiny')) AS varchar), ':', 'tpch.tiny',
           CAST(length(to_utf8('hub_part')) AS varchar), ':', 'hub_part',
           CAST(length(to_utf8(CAST(ps.partkey AS varchar))) AS varchar), ':', CAST(ps.partkey AS varchar)
         ))))) AS part_hk,
         lower(to_hex(sha256(to_utf8(concat(
           CAST(length(to_utf8('v1')) AS varchar), ':', 'v1',
           CAST(length(to_utf8('tpch.tiny')) AS varchar), ':', 'tpch.tiny',
           CAST(length(to_utf8('hub_supplier')) AS varchar), ':', 'hub_supplier',
           CAST(length(to_utf8(CAST(ps.suppkey AS varchar))) AS varchar), ':', CAST(ps.suppkey AS varchar)
         ))))) AS supplier_hk,
         ctx.load_dts, ctx.run_id
  FROM postgresql.stg.partsupp ps CROSS JOIN ctx
)
SELECT s.hk, s.part_hk, s.supplier_hk, s.load_dts, 'tpch.tiny.partsupp', s.run_id
FROM src s
WHERE NOT EXISTS (SELECT 1 FROM postgresql.dds.lnk_part_supplier l WHERE l.hk = s.hk);
