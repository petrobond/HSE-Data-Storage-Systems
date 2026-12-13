INSERT INTO postgresql.dds.sat_customer
  (parent_hk, hashdiff, name, address, phone, acctbal, mktsegment, comment, load_dts, record_source, run_id)
WITH ctx AS (SELECT load_dts, run_id FROM postgresql.stg.run_context),
src AS (
  SELECT lower(to_hex(sha256(to_utf8(concat(
           CAST(length(to_utf8('v1')) AS varchar), ':', 'v1',
           CAST(length(to_utf8('tpch.tiny')) AS varchar), ':', 'tpch.tiny',
           CAST(length(to_utf8('hub_customer')) AS varchar), ':', 'hub_customer',
           CAST(length(to_utf8(CAST(c.custkey AS varchar))) AS varchar), ':', CAST(c.custkey AS varchar)
         ))))) AS parent_hk,
         c.name, c.address, c.phone, CAST(c.acctbal AS DECIMAL(18,2)) AS acctbal,
         c.mktsegment, c.comment, ctx.load_dts, ctx.run_id
  FROM postgresql.stg.customer c CROSS JOIN ctx
),
hashed AS (
  SELECT parent_hk,
         lower(to_hex(sha256(to_utf8(concat(
           CAST(length(to_utf8('v1')) AS varchar), ':', 'v1',
           CAST(length(to_utf8('sat_customer')) AS varchar), ':', 'sat_customer',
           CASE WHEN name IS NULL THEN 'N;' ELSE concat(CAST(length(to_utf8(name)) AS varchar), ':', name) END,
           CASE WHEN address IS NULL THEN 'N;' ELSE concat(CAST(length(to_utf8(address)) AS varchar), ':', address) END,
           CASE WHEN phone IS NULL THEN 'N;' ELSE concat(CAST(length(to_utf8(phone)) AS varchar), ':', phone) END,
           CAST(length(to_utf8(CAST(acctbal AS varchar))) AS varchar), ':', CAST(acctbal AS varchar),
           CASE WHEN mktsegment IS NULL THEN 'N;' ELSE concat(CAST(length(to_utf8(mktsegment)) AS varchar), ':', mktsegment) END,
           CASE WHEN comment IS NULL THEN 'N;' ELSE concat(CAST(length(to_utf8(comment)) AS varchar), ':', comment) END
         ))))) AS hashdiff,
         name, address, phone, acctbal, mktsegment, comment, load_dts, run_id
  FROM src
),
last AS (
  SELECT parent_hk, hashdiff FROM (
    SELECT parent_hk, hashdiff, row_number() OVER (PARTITION BY parent_hk ORDER BY load_dts DESC) AS rn
    FROM postgresql.dds.sat_customer
  ) WHERE rn = 1
)
SELECT h.parent_hk, h.hashdiff, h.name, h.address, h.phone, h.acctbal, h.mktsegment, h.comment,
       h.load_dts, 'tpch.tiny.customer', h.run_id
FROM hashed h LEFT JOIN last l ON l.parent_hk = h.parent_hk
WHERE l.hashdiff IS NULL OR l.hashdiff <> h.hashdiff;
