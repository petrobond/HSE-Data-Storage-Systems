-- >>> ЕДИНСТВЕННЫЙ БЛОК ПАРАМЕТРОВ <<<
-- Для полной загрузки оставьте FULL/NULL. Для загрузки дня замените только
-- строку SELECT на: SELECT 'DAY', DATE '1995-03-15',
-- Время наблюдения пакета фиксируется один раз и монотонно возрастает.
TRUNCATE TABLE postgresql.stg.run_context;
INSERT INTO postgresql.stg.run_context (load_mode, batch_date, load_dts, run_id)
SELECT 'FULL', CAST(NULL AS DATE),
       GREATEST(current_timestamp(6),
                COALESCE((SELECT max(event_dts) FROM postgresql.audit.run_events), current_timestamp(6))
                + INTERVAL '0.000001' SECOND),
       CAST(uuid() AS varchar);
