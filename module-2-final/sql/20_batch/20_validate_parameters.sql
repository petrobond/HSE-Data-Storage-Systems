-- Проверка ровно одной строки контекста, допустимой пары режим/дата и
-- монотонности времени наблюдения. При нарушении CAST(... AS BIGINT)
-- останавливает скрипт до очистки staging и записи DDS.
SELECT CAST(MIN(CASE WHEN ok THEN '1' ELSE 'INVALID RUN CONTEXT' END) AS BIGINT)
FROM (
  SELECT
    (SELECT count(*) FROM postgresql.stg.run_context) = 1
    AND COALESCE((
      SELECT bool_and((load_mode = 'FULL' AND batch_date IS NULL)
                      OR (load_mode = 'DAY' AND batch_date IS NOT NULL))
      FROM postgresql.stg.run_context
    ), FALSE)
    AND COALESCE((
      SELECT bool_and(load_dts >= COALESCE((SELECT max(event_dts) FROM postgresql.audit.run_events), load_dts))
      FROM postgresql.stg.run_context
    ), FALSE) AS ok
) t;

INSERT INTO postgresql.audit.run_events
  (run_id, event, object_name, rows_read, rows_inserted, rows_rejected, event_dts, details, load_mode, batch_date)
SELECT run_id, 'RUN_CONTEXT_VALIDATED', 'stg.run_context', 1, 1, 0,
       current_timestamp(6), NULL, load_mode, batch_date
FROM postgresql.stg.run_context;
