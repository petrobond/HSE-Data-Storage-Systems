INSERT INTO postgresql.dds.sat_supplier
  (parent_hk, hashdiff, name, address, phone, acctbal, comment, load_dts, record_source, run_id)
WITH ctx AS (SELECT load_dts, run_id FROM postgresql.stg.run_context),
src AS (
  SELECT lower(to_hex(sha256(to_utf8(concat(
           CAST(length(to_utf8('v1')) AS varchar), ':', 'v1',
           CAST(length(to_utf8('tpch.tiny')) AS varchar), ':', 'tpch.tiny',
           CAST(length(to_utf8('hub_supplier')) AS varchar), ':', 'hub_supplier',
           CAST(length(to_utf8(CAST(s.suppkey AS varchar))) AS varchar), ':', CAST(s.suppkey AS varchar)
         ))))) AS parent_hk,
         s.name, s.address, s.phone, CAST(s.acctbal AS DECIMAL(18,2)) AS acctbal,
         s.comment, ctx.load_dts, ctx.run_id
  FROM postgresql.stg.supplier s CROSS JOIN ctx
),
hashed AS (
  SELECT parent_hk,
         lower(to_hex(sha256(to_utf8(concat(
           CAST(length(to_utf8('v1')) AS varchar), ':', 'v1',
           CAST(length(to_utf8('sat_supplier')) AS varchar), ':', 'sat_supplier',
           CASE WHEN name IS NULL THEN 'N;' ELSE concat(CAST(length(to_utf8(name)) AS varchar), ':', name) END,
           CASE WHEN address IS NULL THEN 'N;' ELSE concat(CAST(length(to_utf8(address)) AS varchar), ':', address) END,
           CASE WHEN phone IS NULL THEN 'N;' ELSE concat(CAST(length(to_utf8(phone)) AS varchar), ':', phone) END,
           CAST(length(to_utf8(CAST(acctbal AS varchar))) AS varchar), ':', CAST(acctbal AS varchar),
           CASE WHEN comment IS NULL THEN 'N;' ELSE concat(CAST(length(to_utf8(comment)) AS varchar), ':', comment) END
         ))))) AS hashdiff,
         name, address, phone, acctbal, comment, load_dts, run_id
  FROM src
),
last AS (
  SELECT parent_hk, hashdiff FROM (
    SELECT parent_hk, hashdiff, row_number() OVER (PARTITION BY parent_hk ORDER BY load_dts DESC) AS rn
    FROM postgresql.dds.sat_supplier
  ) WHERE rn = 1
)
SELECT h.parent_hk, h.hashdiff, h.name, h.address, h.phone, h.acctbal, h.comment,
       h.load_dts, 'tpch.tiny.supplier', h.run_id
FROM hashed h LEFT JOIN last l ON l.parent_hk = h.parent_hk
WHERE l.hashdiff IS NULL OR l.hashdiff <> h.hashdiff;
