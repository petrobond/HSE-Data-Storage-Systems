INSERT INTO postgresql.dds.lnk_lineitem (hk, order_hk, part_hk, supplier_hk, linenumber, load_dts, record_source, run_id)
WITH ctx AS (SELECT load_dts, run_id FROM postgresql.stg.run_context),
src AS (
  SELECT lower(to_hex(sha256(to_utf8(concat(
           CAST(length(to_utf8('v1')) AS varchar), ':', 'v1',
           CAST(length(to_utf8('tpch.tiny')) AS varchar), ':', 'tpch.tiny',
           CAST(length(to_utf8('lnk_lineitem')) AS varchar), ':', 'lnk_lineitem',
           CAST(length(to_utf8(CAST(l.orderkey AS varchar))) AS varchar), ':', CAST(l.orderkey AS varchar),
           CAST(length(to_utf8(CAST(l.partkey AS varchar))) AS varchar), ':', CAST(l.partkey AS varchar),
           CAST(length(to_utf8(CAST(l.suppkey AS varchar))) AS varchar), ':', CAST(l.suppkey AS varchar),
           CAST(length(to_utf8(CAST(l.linenumber AS varchar))) AS varchar), ':', CAST(l.linenumber AS varchar)
         ))))) AS hk,
         lower(to_hex(sha256(to_utf8(concat(
           CAST(length(to_utf8('v1')) AS varchar), ':', 'v1',
           CAST(length(to_utf8('tpch.tiny')) AS varchar), ':', 'tpch.tiny',
           CAST(length(to_utf8('hub_order')) AS varchar), ':', 'hub_order',
           CAST(length(to_utf8(CAST(l.orderkey AS varchar))) AS varchar), ':', CAST(l.orderkey AS varchar)
         ))))) AS order_hk,
         lower(to_hex(sha256(to_utf8(concat(
           CAST(length(to_utf8('v1')) AS varchar), ':', 'v1',
           CAST(length(to_utf8('tpch.tiny')) AS varchar), ':', 'tpch.tiny',
           CAST(length(to_utf8('hub_part')) AS varchar), ':', 'hub_part',
           CAST(length(to_utf8(CAST(l.partkey AS varchar))) AS varchar), ':', CAST(l.partkey AS varchar)
         ))))) AS part_hk,
         lower(to_hex(sha256(to_utf8(concat(
           CAST(length(to_utf8('v1')) AS varchar), ':', 'v1',
           CAST(length(to_utf8('tpch.tiny')) AS varchar), ':', 'tpch.tiny',
           CAST(length(to_utf8('hub_supplier')) AS varchar), ':', 'hub_supplier',
           CAST(length(to_utf8(CAST(l.suppkey AS varchar))) AS varchar), ':', CAST(l.suppkey AS varchar)
         ))))) AS supplier_hk,
         l.linenumber, ctx.load_dts, ctx.run_id
  FROM postgresql.stg.lineitem l CROSS JOIN ctx
)
SELECT s.hk, s.order_hk, s.part_hk, s.supplier_hk, s.linenumber, s.load_dts, 'tpch.tiny.lineitem', s.run_id
FROM src s
WHERE NOT EXISTS (SELECT 1 FROM postgresql.dds.lnk_lineitem l WHERE l.hk = s.hk);
