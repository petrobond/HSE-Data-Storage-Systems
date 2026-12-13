INSERT INTO postgresql.dds.lnk_customer_nation (hk, customer_hk, nation_hk, load_dts, record_source, run_id)
WITH ctx AS (SELECT load_dts, run_id FROM postgresql.stg.run_context),
src AS (
  SELECT lower(to_hex(sha256(to_utf8(concat(
           CAST(length(to_utf8('v1')) AS varchar), ':', 'v1',
           CAST(length(to_utf8('tpch.tiny')) AS varchar), ':', 'tpch.tiny',
           CAST(length(to_utf8('lnk_customer_nation')) AS varchar), ':', 'lnk_customer_nation',
           CAST(length(to_utf8(CAST(c.custkey AS varchar))) AS varchar), ':', CAST(c.custkey AS varchar),
           CAST(length(to_utf8(CAST(c.nationkey AS varchar))) AS varchar), ':', CAST(c.nationkey AS varchar)
         ))))) AS hk,
         lower(to_hex(sha256(to_utf8(concat(
           CAST(length(to_utf8('v1')) AS varchar), ':', 'v1',
           CAST(length(to_utf8('tpch.tiny')) AS varchar), ':', 'tpch.tiny',
           CAST(length(to_utf8('hub_customer')) AS varchar), ':', 'hub_customer',
           CAST(length(to_utf8(CAST(c.custkey AS varchar))) AS varchar), ':', CAST(c.custkey AS varchar)
         ))))) AS customer_hk,
         lower(to_hex(sha256(to_utf8(concat(
           CAST(length(to_utf8('v1')) AS varchar), ':', 'v1',
           CAST(length(to_utf8('tpch.tiny')) AS varchar), ':', 'tpch.tiny',
           CAST(length(to_utf8('hub_nation')) AS varchar), ':', 'hub_nation',
           CAST(length(to_utf8(CAST(c.nationkey AS varchar))) AS varchar), ':', CAST(c.nationkey AS varchar)
         ))))) AS nation_hk,
         ctx.load_dts, ctx.run_id
  FROM postgresql.stg.customer c CROSS JOIN ctx
)
SELECT s.hk, s.customer_hk, s.nation_hk, s.load_dts, 'tpch.tiny.customer', s.run_id
FROM src s
WHERE NOT EXISTS (SELECT 1 FROM postgresql.dds.lnk_customer_nation l WHERE l.hk = s.hk);
