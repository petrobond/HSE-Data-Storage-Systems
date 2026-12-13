INSERT INTO postgresql.audit.run_events
SELECT rc.run_id, 'STAGING_LOADED', 'stg.region',
       (SELECT count(*) FROM postgresql.stg.region),
       (SELECT count(*) FROM postgresql.stg.region), 0,
       current_timestamp(6), NULL, rc.load_mode, rc.batch_date
FROM postgresql.stg.run_context rc;
INSERT INTO postgresql.audit.run_events
SELECT rc.run_id, 'STAGING_LOADED', 'stg.nation',
       (SELECT count(*) FROM postgresql.stg.nation),
       (SELECT count(*) FROM postgresql.stg.nation), 0,
       current_timestamp(6), NULL, rc.load_mode, rc.batch_date
FROM postgresql.stg.run_context rc;
INSERT INTO postgresql.audit.run_events
SELECT rc.run_id, 'STAGING_LOADED', 'stg.customer',
       (SELECT count(*) FROM postgresql.stg.customer),
       (SELECT count(*) FROM postgresql.stg.customer), 0,
       current_timestamp(6), NULL, rc.load_mode, rc.batch_date
FROM postgresql.stg.run_context rc;
INSERT INTO postgresql.audit.run_events
SELECT rc.run_id, 'STAGING_LOADED', 'stg.supplier',
       (SELECT count(*) FROM postgresql.stg.supplier),
       (SELECT count(*) FROM postgresql.stg.supplier), 0,
       current_timestamp(6), NULL, rc.load_mode, rc.batch_date
FROM postgresql.stg.run_context rc;
INSERT INTO postgresql.audit.run_events
SELECT rc.run_id, 'STAGING_LOADED', 'stg.part',
       (SELECT count(*) FROM postgresql.stg.part),
       (SELECT count(*) FROM postgresql.stg.part), 0,
       current_timestamp(6), NULL, rc.load_mode, rc.batch_date
FROM postgresql.stg.run_context rc;
INSERT INTO postgresql.audit.run_events
SELECT rc.run_id, 'STAGING_LOADED', 'stg.partsupp',
       (SELECT count(*) FROM postgresql.stg.partsupp),
       (SELECT count(*) FROM postgresql.stg.partsupp), 0,
       current_timestamp(6), NULL, rc.load_mode, rc.batch_date
FROM postgresql.stg.run_context rc;
INSERT INTO postgresql.audit.run_events
SELECT rc.run_id, 'STAGING_LOADED', 'stg.orders',
       (SELECT count(*) FROM postgresql.stg.orders),
       (SELECT count(*) FROM postgresql.stg.orders), 0,
       current_timestamp(6), NULL, rc.load_mode, rc.batch_date
FROM postgresql.stg.run_context rc;
INSERT INTO postgresql.audit.run_events
SELECT rc.run_id, 'STAGING_LOADED', 'stg.lineitem',
       (SELECT count(*) FROM postgresql.stg.lineitem),
       (SELECT count(*) FROM postgresql.stg.lineitem), 0,
       current_timestamp(6), NULL, rc.load_mode, rc.batch_date
FROM postgresql.stg.run_context rc;
