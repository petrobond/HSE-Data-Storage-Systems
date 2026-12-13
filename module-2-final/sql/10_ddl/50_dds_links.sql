-- 6 линков. Все ссылки — на hk хабов; lnk_lineitem содержит зависимый linenumber.
CREATE TABLE IF NOT EXISTS postgresql.dds.lnk_nation_region (
  hk VARCHAR(64) NOT NULL,
  nation_hk VARCHAR(64) NOT NULL,
  region_hk VARCHAR(64) NOT NULL,
  load_dts TIMESTAMP(6) WITH TIME ZONE NOT NULL,
  record_source VARCHAR(64) NOT NULL,
  run_id VARCHAR(36) NOT NULL
);

CREATE TABLE IF NOT EXISTS postgresql.dds.lnk_customer_nation (
  hk VARCHAR(64) NOT NULL,
  customer_hk VARCHAR(64) NOT NULL,
  nation_hk VARCHAR(64) NOT NULL,
  load_dts TIMESTAMP(6) WITH TIME ZONE NOT NULL,
  record_source VARCHAR(64) NOT NULL,
  run_id VARCHAR(36) NOT NULL
);

CREATE TABLE IF NOT EXISTS postgresql.dds.lnk_supplier_nation (
  hk VARCHAR(64) NOT NULL,
  supplier_hk VARCHAR(64) NOT NULL,
  nation_hk VARCHAR(64) NOT NULL,
  load_dts TIMESTAMP(6) WITH TIME ZONE NOT NULL,
  record_source VARCHAR(64) NOT NULL,
  run_id VARCHAR(36) NOT NULL
);

CREATE TABLE IF NOT EXISTS postgresql.dds.lnk_order_customer (
  hk VARCHAR(64) NOT NULL,
  order_hk VARCHAR(64) NOT NULL,
  customer_hk VARCHAR(64) NOT NULL,
  load_dts TIMESTAMP(6) WITH TIME ZONE NOT NULL,
  record_source VARCHAR(64) NOT NULL,
  run_id VARCHAR(36) NOT NULL
);

CREATE TABLE IF NOT EXISTS postgresql.dds.lnk_part_supplier (
  hk VARCHAR(64) NOT NULL,
  part_hk VARCHAR(64) NOT NULL,
  supplier_hk VARCHAR(64) NOT NULL,
  load_dts TIMESTAMP(6) WITH TIME ZONE NOT NULL,
  record_source VARCHAR(64) NOT NULL,
  run_id VARCHAR(36) NOT NULL
);

CREATE TABLE IF NOT EXISTS postgresql.dds.lnk_lineitem (
  hk VARCHAR(64) NOT NULL,
  order_hk VARCHAR(64) NOT NULL,
  part_hk VARCHAR(64) NOT NULL,
  supplier_hk VARCHAR(64) NOT NULL,
  linenumber INTEGER NOT NULL,
  load_dts TIMESTAMP(6) WITH TIME ZONE NOT NULL,
  record_source VARCHAR(64) NOT NULL,
  run_id VARCHAR(36) NOT NULL
);
