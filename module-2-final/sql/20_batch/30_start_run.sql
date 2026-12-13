INSERT INTO postgresql.audit.run_events
  (run_id, event, object_name, rows_read, rows_inserted, rows_rejected, event_dts, details, load_mode, batch_date)
SELECT run_id, 'STARTED', 'run', NULL, NULL, NULL,
       current_timestamp(6), 'Пакет принят к исполнению', load_mode, batch_date
FROM postgresql.stg.run_context;
