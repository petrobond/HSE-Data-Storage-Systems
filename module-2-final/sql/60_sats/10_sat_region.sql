INSERT INTO postgresql.dds.sat_region (parent_hk, hashdiff, name, comment, load_dts, record_source, run_id)
WITH ctx AS (SELECT load_dts, run_id FROM postgresql.stg.run_context),
src AS (
  SELECT lower(to_hex(sha256(to_utf8(concat(
           CAST(length(to_utf8('v1')) AS varchar), ':', 'v1',
           CAST(length(to_utf8('tpch.tiny')) AS varchar), ':', 'tpch.tiny',
           CAST(length(to_utf8('hub_region')) AS varchar), ':', 'hub_region',
           CAST(length(to_utf8(CAST(r.regionkey AS varchar))) AS varchar), ':', CAST(r.regionkey AS varchar)
         ))))) AS parent_hk,
         r.name, r.comment, ctx.load_dts, ctx.run_id
  FROM postgresql.stg.region r CROSS JOIN ctx
),
hashed AS (
  SELECT parent_hk,
         lower(to_hex(sha256(to_utf8(concat(
           CAST(length(to_utf8('v1')) AS varchar), ':', 'v1',
           CAST(length(to_utf8('sat_region')) AS varchar), ':', 'sat_region',
           CASE WHEN name IS NULL THEN 'N;' ELSE concat(CAST(length(to_utf8(name)) AS varchar), ':', name) END,
           CASE WHEN comment IS NULL THEN 'N;' ELSE concat(CAST(length(to_utf8(comment)) AS varchar), ':', comment) END
         ))))) AS hashdiff,
         name, comment, load_dts, run_id
  FROM src
),
last AS (
  SELECT parent_hk, hashdiff FROM (
    SELECT parent_hk, hashdiff, row_number() OVER (PARTITION BY parent_hk ORDER BY load_dts DESC) AS rn
    FROM postgresql.dds.sat_region
  ) WHERE rn = 1
)
SELECT h.parent_hk, h.hashdiff, h.name, h.comment, h.load_dts, 'tpch.tiny.region', h.run_id
FROM hashed h LEFT JOIN last l ON l.parent_hk = h.parent_hk
WHERE l.hashdiff IS NULL OR l.hashdiff <> h.hashdiff;
