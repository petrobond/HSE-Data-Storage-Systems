-- 6 хабов. hk — SHA-256 в hex; бизнес-ключ TPC-H — BIGINT.
CREATE TABLE IF NOT EXISTS postgresql.dds.hub_region (
  hk VARCHAR(64) NOT NULL,
  regionkey BIGINT NOT NULL,
  load_dts TIMESTAMP(6) WITH TIME ZONE NOT NULL,
  record_source VARCHAR(64) NOT NULL,
  run_id VARCHAR(36) NOT NULL
);

CREATE TABLE IF NOT EXISTS postgresql.dds.hub_nation (
  hk VARCHAR(64) NOT NULL,
  nationkey BIGINT NOT NULL,
  load_dts TIMESTAMP(6) WITH TIME ZONE NOT NULL,
  record_source VARCHAR(64) NOT NULL,
  run_id VARCHAR(36) NOT NULL
);

CREATE TABLE IF NOT EXISTS postgresql.dds.hub_customer (
  hk VARCHAR(64) NOT NULL,
  custkey BIGINT NOT NULL,
  load_dts TIMESTAMP(6) WITH TIME ZONE NOT NULL,
  record_source VARCHAR(64) NOT NULL,
  run_id VARCHAR(36) NOT NULL
);

CREATE TABLE IF NOT EXISTS postgresql.dds.hub_supplier (
  hk VARCHAR(64) NOT NULL,
  suppkey BIGINT NOT NULL,
  load_dts TIMESTAMP(6) WITH TIME ZONE NOT NULL,
  record_source VARCHAR(64) NOT NULL,
  run_id VARCHAR(36) NOT NULL
);

CREATE TABLE IF NOT EXISTS postgresql.dds.hub_part (
  hk VARCHAR(64) NOT NULL,
  partkey BIGINT NOT NULL,
  load_dts TIMESTAMP(6) WITH TIME ZONE NOT NULL,
  record_source VARCHAR(64) NOT NULL,
  run_id VARCHAR(36) NOT NULL
);

CREATE TABLE IF NOT EXISTS postgresql.dds.hub_order (
  hk VARCHAR(64) NOT NULL,
  orderkey BIGINT NOT NULL,
  load_dts TIMESTAMP(6) WITH TIME ZONE NOT NULL,
  record_source VARCHAR(64) NOT NULL,
  run_id VARCHAR(36) NOT NULL
);
