-- Регионы выбранных стран; в FULL — все.
INSERT INTO postgresql.stg.region
  (regionkey, name, comment)
SELECT r.regionkey, r.name, r.comment
FROM tpch.tiny.region r
WHERE (SELECT load_mode FROM postgresql.stg.run_context) = 'FULL'
   OR r.regionkey IN (SELECT regionkey FROM postgresql.stg.nation);
