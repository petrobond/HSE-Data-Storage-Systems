-- 8 сателлитов. Описательные поля хранятся без усечения; деньги — DECIMAL(18,2).
CREATE TABLE IF NOT EXISTS postgresql.dds.sat_region (
  parent_hk VARCHAR(64) NOT NULL,
  hashdiff VARCHAR(64) NOT NULL,
  name VARCHAR NOT NULL,
  comment VARCHAR,
  load_dts TIMESTAMP(6) WITH TIME ZONE NOT NULL,
  record_source VARCHAR(64) NOT NULL,
  run_id VARCHAR(36) NOT NULL
);

CREATE TABLE IF NOT EXISTS postgresql.dds.sat_nation (
  parent_hk VARCHAR(64) NOT NULL,
  hashdiff VARCHAR(64) NOT NULL,
  name VARCHAR NOT NULL,
  comment VARCHAR,
  load_dts TIMESTAMP(6) WITH TIME ZONE NOT NULL,
  record_source VARCHAR(64) NOT NULL,
  run_id VARCHAR(36) NOT NULL
);

CREATE TABLE IF NOT EXISTS postgresql.dds.sat_customer (
  parent_hk VARCHAR(64) NOT NULL,
  hashdiff VARCHAR(64) NOT NULL,
  name VARCHAR NOT NULL,
  address VARCHAR NOT NULL,
  phone VARCHAR NOT NULL,
  acctbal DECIMAL(18,2) NOT NULL,
  mktsegment VARCHAR NOT NULL,
  comment VARCHAR,
  load_dts TIMESTAMP(6) WITH TIME ZONE NOT NULL,
  record_source VARCHAR(64) NOT NULL,
  run_id VARCHAR(36) NOT NULL
);

CREATE TABLE IF NOT EXISTS postgresql.dds.sat_supplier (
  parent_hk VARCHAR(64) NOT NULL,
  hashdiff VARCHAR(64) NOT NULL,
  name VARCHAR NOT NULL,
  address VARCHAR NOT NULL,
  phone VARCHAR NOT NULL,
  acctbal DECIMAL(18,2) NOT NULL,
  comment VARCHAR,
  load_dts TIMESTAMP(6) WITH TIME ZONE NOT NULL,
  record_source VARCHAR(64) NOT NULL,
  run_id VARCHAR(36) NOT NULL
);

CREATE TABLE IF NOT EXISTS postgresql.dds.sat_part (
  parent_hk VARCHAR(64) NOT NULL,
  hashdiff VARCHAR(64) NOT NULL,
  name VARCHAR NOT NULL,
  mfgr VARCHAR NOT NULL,
  brand VARCHAR NOT NULL,
  type VARCHAR NOT NULL,
  size INTEGER NOT NULL,
  container VARCHAR NOT NULL,
  retailprice DECIMAL(18,2) NOT NULL,
  comment VARCHAR,
  load_dts TIMESTAMP(6) WITH TIME ZONE NOT NULL,
  record_source VARCHAR(64) NOT NULL,
  run_id VARCHAR(36) NOT NULL
);

CREATE TABLE IF NOT EXISTS postgresql.dds.sat_partsupp (
  parent_hk VARCHAR(64) NOT NULL,
  hashdiff VARCHAR(64) NOT NULL,
  availqty INTEGER NOT NULL,
  supplycost DECIMAL(18,2) NOT NULL,
  comment VARCHAR,
  load_dts TIMESTAMP(6) WITH TIME ZONE NOT NULL,
  record_source VARCHAR(64) NOT NULL,
  run_id VARCHAR(36) NOT NULL
);

CREATE TABLE IF NOT EXISTS postgresql.dds.sat_order (
  parent_hk VARCHAR(64) NOT NULL,
  hashdiff VARCHAR(64) NOT NULL,
  orderstatus VARCHAR NOT NULL,
  totalprice DECIMAL(18,2) NOT NULL,
  orderdate DATE NOT NULL,
  orderpriority VARCHAR NOT NULL,
  clerk VARCHAR NOT NULL,
  shippriority INTEGER NOT NULL,
  comment VARCHAR,
  load_dts TIMESTAMP(6) WITH TIME ZONE NOT NULL,
  record_source VARCHAR(64) NOT NULL,
  run_id VARCHAR(36) NOT NULL
);

CREATE TABLE IF NOT EXISTS postgresql.dds.sat_lineitem (
  parent_hk VARCHAR(64) NOT NULL,
  hashdiff VARCHAR(64) NOT NULL,
  quantity DECIMAL(18,2) NOT NULL,
  extendedprice DECIMAL(18,2) NOT NULL,
  discount DECIMAL(18,2) NOT NULL,
  tax DECIMAL(18,2) NOT NULL,
  returnflag VARCHAR NOT NULL,
  linestatus VARCHAR NOT NULL,
  shipdate DATE NOT NULL,
  commitdate DATE NOT NULL,
  receiptdate DATE NOT NULL,
  shipinstruct VARCHAR NOT NULL,
  shipmode VARCHAR NOT NULL,
  comment VARCHAR,
  load_dts TIMESTAMP(6) WITH TIME ZONE NOT NULL,
  record_source VARCHAR(64) NOT NULL,
  run_id VARCHAR(36) NOT NULL
);
