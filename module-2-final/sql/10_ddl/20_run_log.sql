-- Контекст запуска и журналы. Это не таблицы DDS: они не входят в модель 20 таблиц.
CREATE TABLE IF NOT EXISTS postgresql.stg.run_context (
  load_mode VARCHAR(4) NOT NULL,
  batch_date DATE,
  load_dts TIMESTAMP(6) WITH TIME ZONE NOT NULL,
  run_id VARCHAR(36) NOT NULL
);

CREATE TABLE IF NOT EXISTS postgresql.audit.run_events (
  run_id VARCHAR(36) NOT NULL,
  event VARCHAR(32) NOT NULL,
  object_name VARCHAR(64),
  rows_read BIGINT,
  rows_inserted BIGINT,
  rows_rejected BIGINT,
  event_dts TIMESTAMP(6) WITH TIME ZONE NOT NULL,
  details VARCHAR,
  load_mode VARCHAR(4),
  batch_date DATE
);

CREATE TABLE IF NOT EXISTS postgresql.audit.rejects (
  run_id VARCHAR(36) NOT NULL,
  stage VARCHAR(32) NOT NULL,
  source_table VARCHAR(32),
  key_text VARCHAR(256),
  reason VARCHAR(128),
  detected_dts TIMESTAMP(6) WITH TIME ZONE NOT NULL
);

CREATE TABLE IF NOT EXISTS postgresql.audit.reconcile_result (
  run_id VARCHAR(36) NOT NULL,
  relation VARCHAR(20) NOT NULL,
  diff_rows BIGINT NOT NULL,
  checked_dts TIMESTAMP(6) WITH TIME ZONE NOT NULL
);
