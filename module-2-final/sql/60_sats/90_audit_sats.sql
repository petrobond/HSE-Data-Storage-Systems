INSERT INTO postgresql.audit.run_events
SELECT rc.run_id, 'DDS_SATELLITES_LOADED', 'dds.sat_region',
       (SELECT count(*) FROM postgresql.stg.region),
       (SELECT count(*) FROM postgresql.dds.sat_region WHERE run_id = rc.run_id), 0,
       current_timestamp(6), NULL, rc.load_mode, rc.batch_date
FROM postgresql.stg.run_context rc;
INSERT INTO postgresql.audit.run_events
SELECT rc.run_id, 'DDS_SATELLITES_LOADED', 'dds.sat_nation',
       (SELECT count(*) FROM postgresql.stg.nation),
       (SELECT count(*) FROM postgresql.dds.sat_nation WHERE run_id = rc.run_id), 0,
       current_timestamp(6), NULL, rc.load_mode, rc.batch_date
FROM postgresql.stg.run_context rc;
INSERT INTO postgresql.audit.run_events
SELECT rc.run_id, 'DDS_SATELLITES_LOADED', 'dds.sat_customer',
       (SELECT count(*) FROM postgresql.stg.customer),
       (SELECT count(*) FROM postgresql.dds.sat_customer WHERE run_id = rc.run_id), 0,
       current_timestamp(6), NULL, rc.load_mode, rc.batch_date
FROM postgresql.stg.run_context rc;
INSERT INTO postgresql.audit.run_events
SELECT rc.run_id, 'DDS_SATELLITES_LOADED', 'dds.sat_supplier',
       (SELECT count(*) FROM postgresql.stg.supplier),
       (SELECT count(*) FROM postgresql.dds.sat_supplier WHERE run_id = rc.run_id), 0,
       current_timestamp(6), NULL, rc.load_mode, rc.batch_date
FROM postgresql.stg.run_context rc;
INSERT INTO postgresql.audit.run_events
SELECT rc.run_id, 'DDS_SATELLITES_LOADED', 'dds.sat_part',
       (SELECT count(*) FROM postgresql.stg.part),
       (SELECT count(*) FROM postgresql.dds.sat_part WHERE run_id = rc.run_id), 0,
       current_timestamp(6), NULL, rc.load_mode, rc.batch_date
FROM postgresql.stg.run_context rc;
INSERT INTO postgresql.audit.run_events
SELECT rc.run_id, 'DDS_SATELLITES_LOADED', 'dds.sat_partsupp',
       (SELECT count(*) FROM postgresql.stg.partsupp),
       (SELECT count(*) FROM postgresql.dds.sat_partsupp WHERE run_id = rc.run_id), 0,
       current_timestamp(6), NULL, rc.load_mode, rc.batch_date
FROM postgresql.stg.run_context rc;
INSERT INTO postgresql.audit.run_events
SELECT rc.run_id, 'DDS_SATELLITES_LOADED', 'dds.sat_order',
       (SELECT count(*) FROM postgresql.stg.orders),
       (SELECT count(*) FROM postgresql.dds.sat_order WHERE run_id = rc.run_id), 0,
       current_timestamp(6), NULL, rc.load_mode, rc.batch_date
FROM postgresql.stg.run_context rc;
INSERT INTO postgresql.audit.run_events
SELECT rc.run_id, 'DDS_SATELLITES_LOADED', 'dds.sat_lineitem',
       (SELECT count(*) FROM postgresql.stg.lineitem),
       (SELECT count(*) FROM postgresql.dds.sat_lineitem WHERE run_id = rc.run_id), 0,
       current_timestamp(6), NULL, rc.load_mode, rc.batch_date
FROM postgresql.stg.run_context rc;
