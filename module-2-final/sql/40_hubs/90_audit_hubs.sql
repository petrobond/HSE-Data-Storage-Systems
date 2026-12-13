INSERT INTO postgresql.audit.run_events
SELECT rc.run_id, 'DDS_HUBS_LOADED', 'dds.hub_region',
       (SELECT count(*) FROM postgresql.stg.region),
       (SELECT count(*) FROM postgresql.dds.hub_region WHERE run_id = rc.run_id), 0,
       current_timestamp(6), NULL, rc.load_mode, rc.batch_date
FROM postgresql.stg.run_context rc;
INSERT INTO postgresql.audit.run_events
SELECT rc.run_id, 'DDS_HUBS_LOADED', 'dds.hub_nation',
       (SELECT count(*) FROM postgresql.stg.nation),
       (SELECT count(*) FROM postgresql.dds.hub_nation WHERE run_id = rc.run_id), 0,
       current_timestamp(6), NULL, rc.load_mode, rc.batch_date
FROM postgresql.stg.run_context rc;
INSERT INTO postgresql.audit.run_events
SELECT rc.run_id, 'DDS_HUBS_LOADED', 'dds.hub_customer',
       (SELECT count(*) FROM postgresql.stg.customer),
       (SELECT count(*) FROM postgresql.dds.hub_customer WHERE run_id = rc.run_id), 0,
       current_timestamp(6), NULL, rc.load_mode, rc.batch_date
FROM postgresql.stg.run_context rc;
INSERT INTO postgresql.audit.run_events
SELECT rc.run_id, 'DDS_HUBS_LOADED', 'dds.hub_supplier',
       (SELECT count(*) FROM postgresql.stg.supplier),
       (SELECT count(*) FROM postgresql.dds.hub_supplier WHERE run_id = rc.run_id), 0,
       current_timestamp(6), NULL, rc.load_mode, rc.batch_date
FROM postgresql.stg.run_context rc;
INSERT INTO postgresql.audit.run_events
SELECT rc.run_id, 'DDS_HUBS_LOADED', 'dds.hub_part',
       (SELECT count(*) FROM postgresql.stg.part),
       (SELECT count(*) FROM postgresql.dds.hub_part WHERE run_id = rc.run_id), 0,
       current_timestamp(6), NULL, rc.load_mode, rc.batch_date
FROM postgresql.stg.run_context rc;
INSERT INTO postgresql.audit.run_events
SELECT rc.run_id, 'DDS_HUBS_LOADED', 'dds.hub_order',
       (SELECT count(*) FROM postgresql.stg.orders),
       (SELECT count(*) FROM postgresql.dds.hub_order WHERE run_id = rc.run_id), 0,
       current_timestamp(6), NULL, rc.load_mode, rc.batch_date
FROM postgresql.stg.run_context rc;
