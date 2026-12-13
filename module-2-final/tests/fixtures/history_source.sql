DROP SCHEMA IF EXISTS tiny CASCADE;
CREATE SCHEMA tiny;

CREATE TABLE tiny.region (
  regionkey BIGINT, name VARCHAR(25), comment VARCHAR(152)
);
CREATE TABLE tiny.nation (
  nationkey BIGINT, name VARCHAR(25), regionkey BIGINT, comment VARCHAR(152)
);
CREATE TABLE tiny.customer (
  custkey BIGINT, name VARCHAR(25), address VARCHAR(40), nationkey BIGINT,
  phone VARCHAR(15), acctbal DOUBLE PRECISION, mktsegment VARCHAR(10), comment VARCHAR(117)
);
CREATE TABLE tiny.supplier (
  suppkey BIGINT, name VARCHAR(25), address VARCHAR(40), nationkey BIGINT,
  phone VARCHAR(15), acctbal DOUBLE PRECISION, comment VARCHAR(101)
);
CREATE TABLE tiny.part (
  partkey BIGINT, name VARCHAR(55), mfgr VARCHAR(25), brand VARCHAR(10), type VARCHAR(25),
  size INTEGER, container VARCHAR(10), retailprice DOUBLE PRECISION, comment VARCHAR(23)
);
CREATE TABLE tiny.partsupp (
  partkey BIGINT, suppkey BIGINT, availqty INTEGER, supplycost DOUBLE PRECISION, comment VARCHAR(199)
);
CREATE TABLE tiny.orders (
  orderkey BIGINT, custkey BIGINT, orderstatus VARCHAR(1), totalprice DOUBLE PRECISION,
  orderdate DATE, orderpriority VARCHAR(15), clerk VARCHAR(15), shippriority INTEGER, comment VARCHAR(79)
);
CREATE TABLE tiny.lineitem (
  orderkey BIGINT, partkey BIGINT, suppkey BIGINT, linenumber INTEGER,
  quantity DOUBLE PRECISION, extendedprice DOUBLE PRECISION, discount DOUBLE PRECISION, tax DOUBLE PRECISION,
  returnflag VARCHAR(1), linestatus VARCHAR(1), shipdate DATE, commitdate DATE, receiptdate DATE,
  shipinstruct VARCHAR(25), shipmode VARCHAR(10), comment VARCHAR(44)
);

INSERT INTO tiny.region VALUES
  (3, 'EUROPE', 'region europe'),
  (0, 'AFRICA', 'region africa');

INSERT INTO tiny.nation VALUES
  (7, 'GERMANY', 3, 'nation germany'),
  (6, 'FRANCE', 3, 'nation france'),
  (0, 'ALGERIA', 0, 'nation algeria');

INSERT INTO tiny.customer VALUES
  (1, 'Customer#1', 'address one', 6, 'phone-1', 100.00, 'BUILDING', 'customer one'),
  (2, 'Customer#2', 'address two', 0, 'phone-2', -50.00, 'AUTOMOBILE', 'customer without orders');

INSERT INTO tiny.supplier VALUES
  (20, 'Supplier#20', 'supplier address 20', 7, 'phone-20', 10.00, 'supplier twenty'),
  (21, 'Supplier#21', 'supplier address 21', 6, 'phone-21', 20.00, 'supplier twenty one');

INSERT INTO tiny.part VALUES
  (10, 'forest green', 'MFGR#1', 'Brand#1', 'STANDARD', 10, 'SM BOX', 100.00, 'part ten');

INSERT INTO tiny.partsupp VALUES
  (10, 20, 100, 30.00, 'pair 10 20'),
  (10, 21, 100, 45.00, 'pair 10 21');

INSERT INTO tiny.orders VALUES
  (100, 1, 'O', 180.00, DATE '1995-03-15', '1-URGENT', 'clerk1', 0, 'order 100'),
  (101, 1, 'O', 50.00, DATE '1995-03-16', '2-HIGH', 'clerk1', 0, 'order 101');

INSERT INTO tiny.lineitem VALUES
  (100, 10, 20, 1, 2, 100.00, 0.10, 0.00, 'N', 'O', DATE '1995-03-16', DATE '1995-03-15', DATE '1995-03-17', 'DELIVER IN PERSON', 'TRUCK', 'line 100 1'),
  (100, 10, 20, 2, 2, 100.00, 0.10, 0.00, 'N', 'O', DATE '1995-03-16', DATE '1995-03-15', DATE '1995-03-17', 'DELIVER IN PERSON', 'TRUCK', 'line 100 2'),
  (101, 10, 21, 1, 1, 50.00, 0.00, 0.00, 'N', 'O', DATE '1995-03-18', DATE '1995-03-17', DATE '1995-03-19', 'NONE', 'MAIL', 'line 101 1');
