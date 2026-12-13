INSERT INTO postgresql.dds.sat_part
  (parent_hk, hashdiff, name, mfgr, brand, type, size, container, retailprice, comment, load_dts, record_source, run_id)
WITH ctx AS (SELECT load_dts, run_id FROM postgresql.stg.run_context),
src AS (
  SELECT lower(to_hex(sha256(to_utf8(concat(
           CAST(length(to_utf8('v1')) AS varchar), ':', 'v1',
           CAST(length(to_utf8('tpch.tiny')) AS varchar), ':', 'tpch.tiny',
           CAST(length(to_utf8('hub_part')) AS varchar), ':', 'hub_part',
           CAST(length(to_utf8(CAST(p.partkey AS varchar))) AS varchar), ':', CAST(p.partkey AS varchar)
         ))))) AS parent_hk,
         p.name, p.mfgr, p.brand, p.type, p.size, p.container,
         CAST(p.retailprice AS DECIMAL(18,2)) AS retailprice, p.comment, ctx.load_dts, ctx.run_id
  FROM postgresql.stg.part p CROSS JOIN ctx
),
hashed AS (
  SELECT parent_hk,
         lower(to_hex(sha256(to_utf8(concat(
           CAST(length(to_utf8('v1')) AS varchar), ':', 'v1',
           CAST(length(to_utf8('sat_part')) AS varchar), ':', 'sat_part',
           CASE WHEN name IS NULL THEN 'N;' ELSE concat(CAST(length(to_utf8(name)) AS varchar), ':', name) END,
           CASE WHEN mfgr IS NULL THEN 'N;' ELSE concat(CAST(length(to_utf8(mfgr)) AS varchar), ':', mfgr) END,
           CASE WHEN brand IS NULL THEN 'N;' ELSE concat(CAST(length(to_utf8(brand)) AS varchar), ':', brand) END,
           CASE WHEN type IS NULL THEN 'N;' ELSE concat(CAST(length(to_utf8(type)) AS varchar), ':', type) END,
           CAST(length(to_utf8(CAST(size AS varchar))) AS varchar), ':', CAST(size AS varchar),
           CASE WHEN container IS NULL THEN 'N;' ELSE concat(CAST(length(to_utf8(container)) AS varchar), ':', container) END,
           CAST(length(to_utf8(CAST(retailprice AS varchar))) AS varchar), ':', CAST(retailprice AS varchar),
           CASE WHEN comment IS NULL THEN 'N;' ELSE concat(CAST(length(to_utf8(comment)) AS varchar), ':', comment) END
         ))))) AS hashdiff,
         name, mfgr, brand, type, size, container, retailprice, comment, load_dts, run_id
  FROM src
),
last AS (
  SELECT parent_hk, hashdiff FROM (
    SELECT parent_hk, hashdiff, row_number() OVER (PARTITION BY parent_hk ORDER BY load_dts DESC) AS rn
    FROM postgresql.dds.sat_part
  ) WHERE rn = 1
)
SELECT h.parent_hk, h.hashdiff, h.name, h.mfgr, h.brand, h.type, h.size, h.container, h.retailprice, h.comment,
       h.load_dts, 'tpch.tiny.part', h.run_id
FROM hashed h LEFT JOIN last l ON l.parent_hk = h.parent_hk
WHERE l.hashdiff IS NULL OR l.hashdiff <> h.hashdiff;
