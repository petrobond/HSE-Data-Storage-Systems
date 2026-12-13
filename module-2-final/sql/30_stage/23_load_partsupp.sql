-- Только реально встреченные пары (partkey, suppkey), а не два независимых IN.
INSERT INTO postgresql.stg.partsupp
  (partkey, suppkey, availqty, supplycost, comment)
SELECT ps.partkey, ps.suppkey, ps.availqty, ps.supplycost, ps.comment
FROM tpch.tiny.partsupp ps
WHERE (SELECT load_mode FROM postgresql.stg.run_context) = 'FULL'
   OR EXISTS (
       SELECT 1 FROM postgresql.stg.lineitem l
       WHERE l.partkey = ps.partkey AND l.suppkey = ps.suppkey
   );
