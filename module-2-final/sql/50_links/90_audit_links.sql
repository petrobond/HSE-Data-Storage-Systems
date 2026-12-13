INSERT INTO postgresql.audit.run_events
SELECT rc.run_id, 'DDS_LINKS_LOADED', 'dds.lnk_nation_region',
       (SELECT count(*) FROM postgresql.stg.nation),
       (SELECT count(*) FROM postgresql.dds.lnk_nation_region WHERE run_id = rc.run_id), 0,
       current_timestamp(6), NULL, rc.load_mode, rc.batch_date
FROM postgresql.stg.run_context rc;
INSERT INTO postgresql.audit.run_events
SELECT rc.run_id, 'DDS_LINKS_LOADED', 'dds.lnk_customer_nation',
       (SELECT count(*) FROM postgresql.stg.customer),
       (SELECT count(*) FROM postgresql.dds.lnk_customer_nation WHERE run_id = rc.run_id), 0,
       current_timestamp(6), NULL, rc.load_mode, rc.batch_date
FROM postgresql.stg.run_context rc;
INSERT INTO postgresql.audit.run_events
SELECT rc.run_id, 'DDS_LINKS_LOADED', 'dds.lnk_supplier_nation',
       (SELECT count(*) FROM postgresql.stg.supplier),
       (SELECT count(*) FROM postgresql.dds.lnk_supplier_nation WHERE run_id = rc.run_id), 0,
       current_timestamp(6), NULL, rc.load_mode, rc.batch_date
FROM postgresql.stg.run_context rc;
INSERT INTO postgresql.audit.run_events
SELECT rc.run_id, 'DDS_LINKS_LOADED', 'dds.lnk_order_customer',
       (SELECT count(*) FROM postgresql.stg.orders),
       (SELECT count(*) FROM postgresql.dds.lnk_order_customer WHERE run_id = rc.run_id), 0,
       current_timestamp(6), NULL, rc.load_mode, rc.batch_date
FROM postgresql.stg.run_context rc;
INSERT INTO postgresql.audit.run_events
SELECT rc.run_id, 'DDS_LINKS_LOADED', 'dds.lnk_part_supplier',
       (SELECT count(*) FROM postgresql.stg.partsupp),
       (SELECT count(*) FROM postgresql.dds.lnk_part_supplier WHERE run_id = rc.run_id), 0,
       current_timestamp(6), NULL, rc.load_mode, rc.batch_date
FROM postgresql.stg.run_context rc;
INSERT INTO postgresql.audit.run_events
SELECT rc.run_id, 'DDS_LINKS_LOADED', 'dds.lnk_lineitem',
       (SELECT count(*) FROM postgresql.stg.lineitem),
       (SELECT count(*) FROM postgresql.dds.lnk_lineitem WHERE run_id = rc.run_id), 0,
       current_timestamp(6), NULL, rc.load_mode, rc.batch_date
FROM postgresql.stg.run_context rc;
