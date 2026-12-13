-- Итоговая отметка успешного пакета. Строки DDS не меняются.
INSERT INTO postgresql.audit.run_events
  (run_id, event, object_name, rows_read, rows_inserted, rows_rejected, event_dts, details, load_mode, batch_date)
SELECT rc.run_id, 'VERIFIED', 'reconcile',
       (SELECT COALESCE(sum(diff_rows), 0) FROM postgresql.audit.reconcile_result WHERE run_id = rc.run_id),
       0, 0, current_timestamp(6), 'reconcile diff rows', rc.load_mode, rc.batch_date
FROM postgresql.stg.run_context rc;

INSERT INTO postgresql.audit.run_events
  (run_id, event, object_name, rows_read, rows_inserted, rows_rejected, event_dts, details, load_mode, batch_date)
SELECT rc.run_id, 'COMPLETED', 'run',
       (SELECT COALESCE(sum(rows_read), 0) FROM postgresql.audit.run_events WHERE run_id = rc.run_id),
       (SELECT COALESCE(sum(rows_inserted), 0) FROM postgresql.audit.run_events WHERE run_id = rc.run_id),
       (SELECT COALESCE(sum(rows_rejected), 0) FROM postgresql.audit.run_events WHERE run_id = rc.run_id),
       current_timestamp(6), 'Пакет завершён', rc.load_mode, rc.batch_date
FROM postgresql.stg.run_context rc;

SELECT event, object_name, rows_read, rows_inserted, rows_rejected, event_dts
FROM postgresql.audit.run_events
WHERE run_id = (SELECT run_id FROM postgresql.stg.run_context)
ORDER BY event_dts;
