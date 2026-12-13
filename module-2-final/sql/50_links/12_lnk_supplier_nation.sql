INSERT INTO postgresql.dds.lnk_supplier_nation (hk, supplier_hk, nation_hk, load_dts, record_source, run_id)
WITH ctx AS (SELECT load_dts, run_id FROM postgresql.stg.run_context),
src AS (
  SELECT lower(to_hex(sha256(to_utf8(concat(
           CAST(length(to_utf8('v1')) AS varchar), ':', 'v1',
           CAST(length(to_utf8('tpch.tiny')) AS varchar), ':', 'tpch.tiny',
           CAST(length(to_utf8('lnk_supplier_nation')) AS varchar), ':', 'lnk_supplier_nation',
           CAST(length(to_utf8(CAST(s.suppkey AS varchar))) AS varchar), ':', CAST(s.suppkey AS varchar),
           CAST(length(to_utf8(CAST(s.nationkey AS varchar))) AS varchar), ':', CAST(s.nationkey AS varchar)
         ))))) AS hk,
         lower(to_hex(sha256(to_utf8(concat(
           CAST(length(to_utf8('v1')) AS varchar), ':', 'v1',
           CAST(length(to_utf8('tpch.tiny')) AS varchar), ':', 'tpch.tiny',
           CAST(length(to_utf8('hub_supplier')) AS varchar), ':', 'hub_supplier',
           CAST(length(to_utf8(CAST(s.suppkey AS varchar))) AS varchar), ':', CAST(s.suppkey AS varchar)
         ))))) AS supplier_hk,
         lower(to_hex(sha256(to_utf8(concat(
           CAST(length(to_utf8('v1')) AS varchar), ':', 'v1',
           CAST(length(to_utf8('tpch.tiny')) AS varchar), ':', 'tpch.tiny',
           CAST(length(to_utf8('hub_nation')) AS varchar), ':', 'hub_nation',
           CAST(length(to_utf8(CAST(s.nationkey AS varchar))) AS varchar), ':', CAST(s.nationkey AS varchar)
         ))))) AS nation_hk,
         ctx.load_dts, ctx.run_id
  FROM postgresql.stg.supplier s CROSS JOIN ctx
)
SELECT s.hk, s.supplier_hk, s.nation_hk, s.load_dts, 'tpch.tiny.supplier', s.run_id
FROM src s
WHERE NOT EXISTS (SELECT 1 FROM postgresql.dds.lnk_supplier_nation l WHERE l.hk = s.hk);
