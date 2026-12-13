-- Staging содержит только текущий пакет. DDS не очищается.
TRUNCATE TABLE postgresql.stg.orders;
TRUNCATE TABLE postgresql.stg.lineitem;
TRUNCATE TABLE postgresql.stg.customer;
TRUNCATE TABLE postgresql.stg.partsupp;
TRUNCATE TABLE postgresql.stg.part;
TRUNCATE TABLE postgresql.stg.supplier;
TRUNCATE TABLE postgresql.stg.nation;
TRUNCATE TABLE postgresql.stg.region;
