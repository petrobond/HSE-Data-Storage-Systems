INSERT INTO postgresql.dds.sat_partsupp (parent_hk, hashdiff, availqty, supplycost, comment, load_dts, record_source, run_id)
WITH ctx AS (SELECT load_dts, run_id FROM postgresql.stg.run_context),
src AS (
  SELECT lower(to_hex(sha256(to_utf8(concat(
           CAST(length(to_utf8('v1')) AS varchar), ':', 'v1',
           CAST(length(to_utf8('tpch.tiny')) AS varchar), ':', 'tpch.tiny',
           CAST(length(to_utf8('lnk_part_supplier')) AS varchar), ':', 'lnk_part_supplier',
           CAST(length(to_utf8(CAST(ps.partkey AS varchar))) AS varchar), ':', CAST(ps.partkey AS varchar),
           CAST(length(to_utf8(CAST(ps.suppkey AS varchar))) AS varchar), ':', CAST(ps.suppkey AS varchar)
         ))))) AS parent_hk,
         ps.availqty, CAST(ps.supplycost AS DECIMAL(18,2)) AS supplycost,
         ps.comment, ctx.load_dts, ctx.run_id
  FROM postgresql.stg.partsupp ps CROSS JOIN ctx
),
hashed AS (
  SELECT parent_hk,
         lower(to_hex(sha256(to_utf8(concat(
           CAST(length(to_utf8('v1')) AS varchar), ':', 'v1',
           CAST(length(to_utf8('sat_partsupp')) AS varchar), ':', 'sat_partsupp',
           CAST(length(to_utf8(CAST(availqty AS varchar))) AS varchar), ':', CAST(availqty AS varchar),
           CAST(length(to_utf8(CAST(supplycost AS varchar))) AS varchar), ':', CAST(supplycost AS varchar),
           CASE WHEN comment IS NULL THEN 'N;' ELSE concat(CAST(length(to_utf8(comment)) AS varchar), ':', comment) END
         ))))) AS hashdiff,
         availqty, supplycost, comment, load_dts, run_id
  FROM src
),
last AS (
  SELECT parent_hk, hashdiff FROM (
    SELECT parent_hk, hashdiff, row_number() OVER (PARTITION BY parent_hk ORDER BY load_dts DESC) AS rn
    FROM postgresql.dds.sat_partsupp
  ) WHERE rn = 1
)
SELECT h.parent_hk, h.hashdiff, h.availqty, h.supplycost, h.comment, h.load_dts, 'tpch.tiny.partsupp', h.run_id
FROM hashed h LEFT JOIN last l ON l.parent_hk = h.parent_hk
WHERE l.hashdiff IS NULL OR l.hashdiff <> h.hashdiff;
