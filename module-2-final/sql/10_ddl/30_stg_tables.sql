-- Staging: точная копия текущего пакета с типами источника TPC-H.
-- Физические PK здесь не объявляются: дубли и NULL ловятся проверками входа.
CREATE TABLE IF NOT EXISTS postgresql.stg.region (
  regionkey BIGINT NOT NULL,
  name VARCHAR(25) NOT NULL,
  comment VARCHAR(152)
);

CREATE TABLE IF NOT EXISTS postgresql.stg.nation (
  nationkey BIGINT NOT NULL,
  name VARCHAR(25) NOT NULL,
  regionkey BIGINT NOT NULL,
  comment VARCHAR(152)
);

CREATE TABLE IF NOT EXISTS postgresql.stg.customer (
  custkey BIGINT NOT NULL,
  name VARCHAR(25) NOT NULL,
  address VARCHAR(40) NOT NULL,
  nationkey BIGINT NOT NULL,
  phone VARCHAR(15) NOT NULL,
  acctbal DOUBLE NOT NULL,
  mktsegment VARCHAR(10) NOT NULL,
  comment VARCHAR(117)
);

CREATE TABLE IF NOT EXISTS postgresql.stg.supplier (
  suppkey BIGINT NOT NULL,
  name VARCHAR(25) NOT NULL,
  address VARCHAR(40) NOT NULL,
  nationkey BIGINT NOT NULL,
  phone VARCHAR(15) NOT NULL,
  acctbal DOUBLE NOT NULL,
  comment VARCHAR(101)
);

CREATE TABLE IF NOT EXISTS postgresql.stg.part (
  partkey BIGINT NOT NULL,
  name VARCHAR(55) NOT NULL,
  mfgr VARCHAR(25) NOT NULL,
  brand VARCHAR(10) NOT NULL,
  type VARCHAR(25) NOT NULL,
  size INTEGER NOT NULL,
  container VARCHAR(10) NOT NULL,
  retailprice DOUBLE NOT NULL,
  comment VARCHAR(23)
);

CREATE TABLE IF NOT EXISTS postgresql.stg.partsupp (
  partkey BIGINT NOT NULL,
  suppkey BIGINT NOT NULL,
  availqty INTEGER NOT NULL,
  supplycost DOUBLE NOT NULL,
  comment VARCHAR(199)
);

CREATE TABLE IF NOT EXISTS postgresql.stg.orders (
  orderkey BIGINT NOT NULL,
  custkey BIGINT NOT NULL,
  orderstatus VARCHAR(1) NOT NULL,
  totalprice DOUBLE NOT NULL,
  orderdate DATE NOT NULL,
  orderpriority VARCHAR(15) NOT NULL,
  clerk VARCHAR(15) NOT NULL,
  shippriority INTEGER NOT NULL,
  comment VARCHAR(79)
);

CREATE TABLE IF NOT EXISTS postgresql.stg.lineitem (
  orderkey BIGINT NOT NULL,
  partkey BIGINT NOT NULL,
  suppkey BIGINT NOT NULL,
  linenumber INTEGER NOT NULL,
  quantity DOUBLE NOT NULL,
  extendedprice DOUBLE NOT NULL,
  discount DOUBLE NOT NULL,
  tax DOUBLE NOT NULL,
  returnflag VARCHAR(1) NOT NULL,
  linestatus VARCHAR(1) NOT NULL,
  shipdate DATE NOT NULL,
  commitdate DATE NOT NULL,
  receiptdate DATE NOT NULL,
  shipinstruct VARCHAR(25) NOT NULL,
  shipmode VARCHAR(10) NOT NULL,
  comment VARCHAR(44)
);
