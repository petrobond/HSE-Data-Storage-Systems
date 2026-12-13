-- ============================================================================
-- DDS/Data Vault на Trino и PostgreSQL · итоговое ДЗ модуля 2
-- Версия: 1.0.0
-- Источник: tpch.tiny (TPC-H 3.0.1, схема tiny)
-- Каталог PostgreSQL: postgresql; схемы: stg, dds, audit
-- Режим запуска: FULL; дата: NULL; ограничения: physical
-- Модель: 6 хабов, 6 линков, 8 сателлитов; 20 таблиц DDS; 61 исходное поле
-- Сборка: scripts/build_sql.py; внешние файлы и шаблоны не нужны
-- Проверки: 10_counts.sql, 20_reconcile.sql, 40_constraints.sql, Q9, история, трассировка
-- Порядок: preflight -> DDL -> параметры -> staging -> DDS -> проверки -> демо
-- Параметры: единственный блок в разделе 20_batch/10_parameters.sql
-- В SQL-клиенте выполняйте скрипт целиком с остановкой при первой ошибке.
-- ============================================================================
-- ==== sql/00_preflight/10_environment.sql ====
-- Диагностика стенда. Только чтение и SET SESSION.
SET TIME ZONE 'UTC';
SELECT version() AS trino_version;
SHOW CATALOGS;
SHOW SCHEMAS FROM tpch;
SELECT 'region' AS table_name, count(*) AS rows FROM tpch.tiny.region
UNION ALL SELECT 'nation', count(*) FROM tpch.tiny.nation
UNION ALL SELECT 'customer', count(*) FROM tpch.tiny.customer
UNION ALL SELECT 'supplier', count(*) FROM tpch.tiny.supplier
UNION ALL SELECT 'part', count(*) FROM tpch.tiny.part
UNION ALL SELECT 'partsupp', count(*) FROM tpch.tiny.partsupp
UNION ALL SELECT 'orders', count(*) FROM tpch.tiny.orders
UNION ALL SELECT 'lineitem', count(*) FROM tpch.tiny.lineitem
ORDER BY 1;

-- ==== sql/00_preflight/20_source_profile.sql ====
-- Профиль источника: типы колонок видны в клиенте до загрузки.
DESCRIBE tpch.tiny.region;
DESCRIBE tpch.tiny.nation;
DESCRIBE tpch.tiny.customer;
DESCRIBE tpch.tiny.supplier;
DESCRIBE tpch.tiny.part;
DESCRIBE tpch.tiny.partsupp;
DESCRIBE tpch.tiny.orders;
DESCRIBE tpch.tiny.lineitem;

-- ==== sql/10_ddl/10_schemas.sql ====
-- Схемы проекта. Все объекты создаются через Trino в PostgreSQL.
CREATE SCHEMA IF NOT EXISTS postgresql.stg;
CREATE SCHEMA IF NOT EXISTS postgresql.dds;
CREATE SCHEMA IF NOT EXISTS postgresql.audit;

-- ==== sql/10_ddl/20_run_log.sql ====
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

-- ==== sql/10_ddl/30_stg_tables.sql ====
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

-- ==== sql/10_ddl/40_dds_hubs.sql ====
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

-- ==== sql/10_ddl/50_dds_links.sql ====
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

-- ==== sql/10_ddl/60_dds_sats.sql ====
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

-- ==== sql/10_ddl/70_dds_constraints.sql ====
-- Физические ограничения PostgreSQL. Создаются через native DDL, потому что
-- Trino CREATE TABLE поддерживает только NOT NULL. DO-блок идемпотентен:
-- повторный запуск не меняет уже существующие ограничения.
CALL postgresql.system.execute(query => 'DO $$ BEGIN IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conname = ''hub_region_pkey'' AND conrelid = ''dds.hub_region''::regclass) THEN ALTER TABLE dds.hub_region ADD CONSTRAINT hub_region_pkey PRIMARY KEY (hk); END IF; END $$');
CALL postgresql.system.execute(query => 'DO $$ BEGIN IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conname = ''hub_region_regionkey_uk'' AND conrelid = ''dds.hub_region''::regclass) THEN ALTER TABLE dds.hub_region ADD CONSTRAINT hub_region_regionkey_uk UNIQUE (regionkey); END IF; END $$');
CALL postgresql.system.execute(query => 'DO $$ BEGIN IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conname = ''hub_nation_pkey'' AND conrelid = ''dds.hub_nation''::regclass) THEN ALTER TABLE dds.hub_nation ADD CONSTRAINT hub_nation_pkey PRIMARY KEY (hk); END IF; END $$');
CALL postgresql.system.execute(query => 'DO $$ BEGIN IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conname = ''hub_nation_nationkey_uk'' AND conrelid = ''dds.hub_nation''::regclass) THEN ALTER TABLE dds.hub_nation ADD CONSTRAINT hub_nation_nationkey_uk UNIQUE (nationkey); END IF; END $$');
CALL postgresql.system.execute(query => 'DO $$ BEGIN IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conname = ''hub_customer_pkey'' AND conrelid = ''dds.hub_customer''::regclass) THEN ALTER TABLE dds.hub_customer ADD CONSTRAINT hub_customer_pkey PRIMARY KEY (hk); END IF; END $$');
CALL postgresql.system.execute(query => 'DO $$ BEGIN IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conname = ''hub_customer_custkey_uk'' AND conrelid = ''dds.hub_customer''::regclass) THEN ALTER TABLE dds.hub_customer ADD CONSTRAINT hub_customer_custkey_uk UNIQUE (custkey); END IF; END $$');
CALL postgresql.system.execute(query => 'DO $$ BEGIN IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conname = ''hub_supplier_pkey'' AND conrelid = ''dds.hub_supplier''::regclass) THEN ALTER TABLE dds.hub_supplier ADD CONSTRAINT hub_supplier_pkey PRIMARY KEY (hk); END IF; END $$');
CALL postgresql.system.execute(query => 'DO $$ BEGIN IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conname = ''hub_supplier_suppkey_uk'' AND conrelid = ''dds.hub_supplier''::regclass) THEN ALTER TABLE dds.hub_supplier ADD CONSTRAINT hub_supplier_suppkey_uk UNIQUE (suppkey); END IF; END $$');
CALL postgresql.system.execute(query => 'DO $$ BEGIN IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conname = ''hub_part_pkey'' AND conrelid = ''dds.hub_part''::regclass) THEN ALTER TABLE dds.hub_part ADD CONSTRAINT hub_part_pkey PRIMARY KEY (hk); END IF; END $$');
CALL postgresql.system.execute(query => 'DO $$ BEGIN IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conname = ''hub_part_partkey_uk'' AND conrelid = ''dds.hub_part''::regclass) THEN ALTER TABLE dds.hub_part ADD CONSTRAINT hub_part_partkey_uk UNIQUE (partkey); END IF; END $$');
CALL postgresql.system.execute(query => 'DO $$ BEGIN IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conname = ''hub_order_pkey'' AND conrelid = ''dds.hub_order''::regclass) THEN ALTER TABLE dds.hub_order ADD CONSTRAINT hub_order_pkey PRIMARY KEY (hk); END IF; END $$');
CALL postgresql.system.execute(query => 'DO $$ BEGIN IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conname = ''hub_order_orderkey_uk'' AND conrelid = ''dds.hub_order''::regclass) THEN ALTER TABLE dds.hub_order ADD CONSTRAINT hub_order_orderkey_uk UNIQUE (orderkey); END IF; END $$');
CALL postgresql.system.execute(query => 'DO $$ BEGIN IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conname = ''lnk_nation_region_pkey'' AND conrelid = ''dds.lnk_nation_region''::regclass) THEN ALTER TABLE dds.lnk_nation_region ADD CONSTRAINT lnk_nation_region_pkey PRIMARY KEY (hk); END IF; END $$');
CALL postgresql.system.execute(query => 'DO $$ BEGIN IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conname = ''lnk_nation_region_nation_uk'' AND conrelid = ''dds.lnk_nation_region''::regclass) THEN ALTER TABLE dds.lnk_nation_region ADD CONSTRAINT lnk_nation_region_nation_uk UNIQUE (nation_hk); END IF; END $$');
CALL postgresql.system.execute(query => 'DO $$ BEGIN IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conname = ''lnk_nation_region_nation_fk'' AND conrelid = ''dds.lnk_nation_region''::regclass) THEN ALTER TABLE dds.lnk_nation_region ADD CONSTRAINT lnk_nation_region_nation_fk FOREIGN KEY (nation_hk) REFERENCES dds.hub_nation(hk); END IF; END $$');
CALL postgresql.system.execute(query => 'DO $$ BEGIN IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conname = ''lnk_nation_region_region_fk'' AND conrelid = ''dds.lnk_nation_region''::regclass) THEN ALTER TABLE dds.lnk_nation_region ADD CONSTRAINT lnk_nation_region_region_fk FOREIGN KEY (region_hk) REFERENCES dds.hub_region(hk); END IF; END $$');
CALL postgresql.system.execute(query => 'DO $$ BEGIN IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conname = ''lnk_customer_nation_pkey'' AND conrelid = ''dds.lnk_customer_nation''::regclass) THEN ALTER TABLE dds.lnk_customer_nation ADD CONSTRAINT lnk_customer_nation_pkey PRIMARY KEY (hk); END IF; END $$');
CALL postgresql.system.execute(query => 'DO $$ BEGIN IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conname = ''lnk_customer_nation_customer_uk'' AND conrelid = ''dds.lnk_customer_nation''::regclass) THEN ALTER TABLE dds.lnk_customer_nation ADD CONSTRAINT lnk_customer_nation_customer_uk UNIQUE (customer_hk); END IF; END $$');
CALL postgresql.system.execute(query => 'DO $$ BEGIN IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conname = ''lnk_customer_nation_customer_fk'' AND conrelid = ''dds.lnk_customer_nation''::regclass) THEN ALTER TABLE dds.lnk_customer_nation ADD CONSTRAINT lnk_customer_nation_customer_fk FOREIGN KEY (customer_hk) REFERENCES dds.hub_customer(hk); END IF; END $$');
CALL postgresql.system.execute(query => 'DO $$ BEGIN IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conname = ''lnk_customer_nation_nation_fk'' AND conrelid = ''dds.lnk_customer_nation''::regclass) THEN ALTER TABLE dds.lnk_customer_nation ADD CONSTRAINT lnk_customer_nation_nation_fk FOREIGN KEY (nation_hk) REFERENCES dds.hub_nation(hk); END IF; END $$');
CALL postgresql.system.execute(query => 'DO $$ BEGIN IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conname = ''lnk_supplier_nation_pkey'' AND conrelid = ''dds.lnk_supplier_nation''::regclass) THEN ALTER TABLE dds.lnk_supplier_nation ADD CONSTRAINT lnk_supplier_nation_pkey PRIMARY KEY (hk); END IF; END $$');
CALL postgresql.system.execute(query => 'DO $$ BEGIN IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conname = ''lnk_supplier_nation_supplier_uk'' AND conrelid = ''dds.lnk_supplier_nation''::regclass) THEN ALTER TABLE dds.lnk_supplier_nation ADD CONSTRAINT lnk_supplier_nation_supplier_uk UNIQUE (supplier_hk); END IF; END $$');
CALL postgresql.system.execute(query => 'DO $$ BEGIN IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conname = ''lnk_supplier_nation_supplier_fk'' AND conrelid = ''dds.lnk_supplier_nation''::regclass) THEN ALTER TABLE dds.lnk_supplier_nation ADD CONSTRAINT lnk_supplier_nation_supplier_fk FOREIGN KEY (supplier_hk) REFERENCES dds.hub_supplier(hk); END IF; END $$');
CALL postgresql.system.execute(query => 'DO $$ BEGIN IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conname = ''lnk_supplier_nation_nation_fk'' AND conrelid = ''dds.lnk_supplier_nation''::regclass) THEN ALTER TABLE dds.lnk_supplier_nation ADD CONSTRAINT lnk_supplier_nation_nation_fk FOREIGN KEY (nation_hk) REFERENCES dds.hub_nation(hk); END IF; END $$');
CALL postgresql.system.execute(query => 'DO $$ BEGIN IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conname = ''lnk_order_customer_pkey'' AND conrelid = ''dds.lnk_order_customer''::regclass) THEN ALTER TABLE dds.lnk_order_customer ADD CONSTRAINT lnk_order_customer_pkey PRIMARY KEY (hk); END IF; END $$');
CALL postgresql.system.execute(query => 'DO $$ BEGIN IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conname = ''lnk_order_customer_order_uk'' AND conrelid = ''dds.lnk_order_customer''::regclass) THEN ALTER TABLE dds.lnk_order_customer ADD CONSTRAINT lnk_order_customer_order_uk UNIQUE (order_hk); END IF; END $$');
CALL postgresql.system.execute(query => 'DO $$ BEGIN IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conname = ''lnk_order_customer_order_fk'' AND conrelid = ''dds.lnk_order_customer''::regclass) THEN ALTER TABLE dds.lnk_order_customer ADD CONSTRAINT lnk_order_customer_order_fk FOREIGN KEY (order_hk) REFERENCES dds.hub_order(hk); END IF; END $$');
CALL postgresql.system.execute(query => 'DO $$ BEGIN IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conname = ''lnk_order_customer_customer_fk'' AND conrelid = ''dds.lnk_order_customer''::regclass) THEN ALTER TABLE dds.lnk_order_customer ADD CONSTRAINT lnk_order_customer_customer_fk FOREIGN KEY (customer_hk) REFERENCES dds.hub_customer(hk); END IF; END $$');
CALL postgresql.system.execute(query => 'DO $$ BEGIN IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conname = ''lnk_part_supplier_pkey'' AND conrelid = ''dds.lnk_part_supplier''::regclass) THEN ALTER TABLE dds.lnk_part_supplier ADD CONSTRAINT lnk_part_supplier_pkey PRIMARY KEY (hk); END IF; END $$');
CALL postgresql.system.execute(query => 'DO $$ BEGIN IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conname = ''lnk_part_supplier_grain_uk'' AND conrelid = ''dds.lnk_part_supplier''::regclass) THEN ALTER TABLE dds.lnk_part_supplier ADD CONSTRAINT lnk_part_supplier_grain_uk UNIQUE (part_hk, supplier_hk); END IF; END $$');
CALL postgresql.system.execute(query => 'DO $$ BEGIN IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conname = ''lnk_part_supplier_part_fk'' AND conrelid = ''dds.lnk_part_supplier''::regclass) THEN ALTER TABLE dds.lnk_part_supplier ADD CONSTRAINT lnk_part_supplier_part_fk FOREIGN KEY (part_hk) REFERENCES dds.hub_part(hk); END IF; END $$');
CALL postgresql.system.execute(query => 'DO $$ BEGIN IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conname = ''lnk_part_supplier_supplier_fk'' AND conrelid = ''dds.lnk_part_supplier''::regclass) THEN ALTER TABLE dds.lnk_part_supplier ADD CONSTRAINT lnk_part_supplier_supplier_fk FOREIGN KEY (supplier_hk) REFERENCES dds.hub_supplier(hk); END IF; END $$');
CALL postgresql.system.execute(query => 'DO $$ BEGIN IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conname = ''lnk_lineitem_pkey'' AND conrelid = ''dds.lnk_lineitem''::regclass) THEN ALTER TABLE dds.lnk_lineitem ADD CONSTRAINT lnk_lineitem_pkey PRIMARY KEY (hk); END IF; END $$');
CALL postgresql.system.execute(query => 'DO $$ BEGIN IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conname = ''lnk_lineitem_grain_uk'' AND conrelid = ''dds.lnk_lineitem''::regclass) THEN ALTER TABLE dds.lnk_lineitem ADD CONSTRAINT lnk_lineitem_grain_uk UNIQUE (order_hk, linenumber); END IF; END $$');
CALL postgresql.system.execute(query => 'DO $$ BEGIN IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conname = ''lnk_lineitem_order_fk'' AND conrelid = ''dds.lnk_lineitem''::regclass) THEN ALTER TABLE dds.lnk_lineitem ADD CONSTRAINT lnk_lineitem_order_fk FOREIGN KEY (order_hk) REFERENCES dds.hub_order(hk); END IF; END $$');
CALL postgresql.system.execute(query => 'DO $$ BEGIN IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conname = ''lnk_lineitem_part_fk'' AND conrelid = ''dds.lnk_lineitem''::regclass) THEN ALTER TABLE dds.lnk_lineitem ADD CONSTRAINT lnk_lineitem_part_fk FOREIGN KEY (part_hk) REFERENCES dds.hub_part(hk); END IF; END $$');
CALL postgresql.system.execute(query => 'DO $$ BEGIN IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conname = ''lnk_lineitem_supplier_fk'' AND conrelid = ''dds.lnk_lineitem''::regclass) THEN ALTER TABLE dds.lnk_lineitem ADD CONSTRAINT lnk_lineitem_supplier_fk FOREIGN KEY (supplier_hk) REFERENCES dds.hub_supplier(hk); END IF; END $$');
CALL postgresql.system.execute(query => 'DO $$ BEGIN IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conname = ''lnk_lineitem_part_supplier_fk'' AND conrelid = ''dds.lnk_lineitem''::regclass) THEN ALTER TABLE dds.lnk_lineitem ADD CONSTRAINT lnk_lineitem_part_supplier_fk FOREIGN KEY (part_hk, supplier_hk) REFERENCES dds.lnk_part_supplier(part_hk, supplier_hk); END IF; END $$');
CALL postgresql.system.execute(query => 'DO $$ BEGIN IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conname = ''sat_region_pkey'' AND conrelid = ''dds.sat_region''::regclass) THEN ALTER TABLE dds.sat_region ADD CONSTRAINT sat_region_pkey PRIMARY KEY (parent_hk, load_dts); END IF; END $$');
CALL postgresql.system.execute(query => 'DO $$ BEGIN IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conname = ''sat_region_parent_fk'' AND conrelid = ''dds.sat_region''::regclass) THEN ALTER TABLE dds.sat_region ADD CONSTRAINT sat_region_parent_fk FOREIGN KEY (parent_hk) REFERENCES dds.hub_region(hk); END IF; END $$');
CALL postgresql.system.execute(query => 'DO $$ BEGIN IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conname = ''sat_nation_pkey'' AND conrelid = ''dds.sat_nation''::regclass) THEN ALTER TABLE dds.sat_nation ADD CONSTRAINT sat_nation_pkey PRIMARY KEY (parent_hk, load_dts); END IF; END $$');
CALL postgresql.system.execute(query => 'DO $$ BEGIN IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conname = ''sat_nation_parent_fk'' AND conrelid = ''dds.sat_nation''::regclass) THEN ALTER TABLE dds.sat_nation ADD CONSTRAINT sat_nation_parent_fk FOREIGN KEY (parent_hk) REFERENCES dds.hub_nation(hk); END IF; END $$');
CALL postgresql.system.execute(query => 'DO $$ BEGIN IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conname = ''sat_customer_pkey'' AND conrelid = ''dds.sat_customer''::regclass) THEN ALTER TABLE dds.sat_customer ADD CONSTRAINT sat_customer_pkey PRIMARY KEY (parent_hk, load_dts); END IF; END $$');
CALL postgresql.system.execute(query => 'DO $$ BEGIN IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conname = ''sat_customer_parent_fk'' AND conrelid = ''dds.sat_customer''::regclass) THEN ALTER TABLE dds.sat_customer ADD CONSTRAINT sat_customer_parent_fk FOREIGN KEY (parent_hk) REFERENCES dds.hub_customer(hk); END IF; END $$');
CALL postgresql.system.execute(query => 'DO $$ BEGIN IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conname = ''sat_supplier_pkey'' AND conrelid = ''dds.sat_supplier''::regclass) THEN ALTER TABLE dds.sat_supplier ADD CONSTRAINT sat_supplier_pkey PRIMARY KEY (parent_hk, load_dts); END IF; END $$');
CALL postgresql.system.execute(query => 'DO $$ BEGIN IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conname = ''sat_supplier_parent_fk'' AND conrelid = ''dds.sat_supplier''::regclass) THEN ALTER TABLE dds.sat_supplier ADD CONSTRAINT sat_supplier_parent_fk FOREIGN KEY (parent_hk) REFERENCES dds.hub_supplier(hk); END IF; END $$');
CALL postgresql.system.execute(query => 'DO $$ BEGIN IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conname = ''sat_part_pkey'' AND conrelid = ''dds.sat_part''::regclass) THEN ALTER TABLE dds.sat_part ADD CONSTRAINT sat_part_pkey PRIMARY KEY (parent_hk, load_dts); END IF; END $$');
CALL postgresql.system.execute(query => 'DO $$ BEGIN IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conname = ''sat_part_parent_fk'' AND conrelid = ''dds.sat_part''::regclass) THEN ALTER TABLE dds.sat_part ADD CONSTRAINT sat_part_parent_fk FOREIGN KEY (parent_hk) REFERENCES dds.hub_part(hk); END IF; END $$');
CALL postgresql.system.execute(query => 'DO $$ BEGIN IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conname = ''sat_partsupp_pkey'' AND conrelid = ''dds.sat_partsupp''::regclass) THEN ALTER TABLE dds.sat_partsupp ADD CONSTRAINT sat_partsupp_pkey PRIMARY KEY (parent_hk, load_dts); END IF; END $$');
CALL postgresql.system.execute(query => 'DO $$ BEGIN IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conname = ''sat_partsupp_parent_fk'' AND conrelid = ''dds.sat_partsupp''::regclass) THEN ALTER TABLE dds.sat_partsupp ADD CONSTRAINT sat_partsupp_parent_fk FOREIGN KEY (parent_hk) REFERENCES dds.lnk_part_supplier(hk); END IF; END $$');
CALL postgresql.system.execute(query => 'DO $$ BEGIN IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conname = ''sat_order_pkey'' AND conrelid = ''dds.sat_order''::regclass) THEN ALTER TABLE dds.sat_order ADD CONSTRAINT sat_order_pkey PRIMARY KEY (parent_hk, load_dts); END IF; END $$');
CALL postgresql.system.execute(query => 'DO $$ BEGIN IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conname = ''sat_order_parent_fk'' AND conrelid = ''dds.sat_order''::regclass) THEN ALTER TABLE dds.sat_order ADD CONSTRAINT sat_order_parent_fk FOREIGN KEY (parent_hk) REFERENCES dds.hub_order(hk); END IF; END $$');
CALL postgresql.system.execute(query => 'DO $$ BEGIN IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conname = ''sat_lineitem_pkey'' AND conrelid = ''dds.sat_lineitem''::regclass) THEN ALTER TABLE dds.sat_lineitem ADD CONSTRAINT sat_lineitem_pkey PRIMARY KEY (parent_hk, load_dts); END IF; END $$');
CALL postgresql.system.execute(query => 'DO $$ BEGIN IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conname = ''sat_lineitem_parent_fk'' AND conrelid = ''dds.sat_lineitem''::regclass) THEN ALTER TABLE dds.sat_lineitem ADD CONSTRAINT sat_lineitem_parent_fk FOREIGN KEY (parent_hk) REFERENCES dds.lnk_lineitem(hk); END IF; END $$');

-- ==== @generated/verify_schema.sql ====
-- Сгенерировано gen_verify_schema.py из tests/expected_schema.json.
-- Сравнивает каталог PostgreSQL с ожидаемой схемой и останавливает скрипт
-- до очистки staging и записи DDS при любом расхождении.
WITH expected AS (
  SELECT * FROM (VALUES
    ('audit', 'reconcile_result', 'run_id', 'varchar(36)', 'NO'),
    ('audit', 'reconcile_result', 'relation', 'varchar(20)', 'NO'),
    ('audit', 'reconcile_result', 'diff_rows', 'bigint', 'NO'),
    ('audit', 'reconcile_result', 'checked_dts', 'timestamp(6) with time zone', 'NO'),
    ('audit', 'rejects', 'run_id', 'varchar(36)', 'NO'),
    ('audit', 'rejects', 'stage', 'varchar(32)', 'NO'),
    ('audit', 'rejects', 'source_table', 'varchar(32)', 'YES'),
    ('audit', 'rejects', 'key_text', 'varchar(256)', 'YES'),
    ('audit', 'rejects', 'reason', 'varchar(128)', 'YES'),
    ('audit', 'rejects', 'detected_dts', 'timestamp(6) with time zone', 'NO'),
    ('audit', 'run_events', 'run_id', 'varchar(36)', 'NO'),
    ('audit', 'run_events', 'event', 'varchar(32)', 'NO'),
    ('audit', 'run_events', 'object_name', 'varchar(64)', 'YES'),
    ('audit', 'run_events', 'rows_read', 'bigint', 'YES'),
    ('audit', 'run_events', 'rows_inserted', 'bigint', 'YES'),
    ('audit', 'run_events', 'rows_rejected', 'bigint', 'YES'),
    ('audit', 'run_events', 'event_dts', 'timestamp(6) with time zone', 'NO'),
    ('audit', 'run_events', 'details', 'varchar', 'YES'),
    ('audit', 'run_events', 'load_mode', 'varchar(4)', 'YES'),
    ('audit', 'run_events', 'batch_date', 'date', 'YES'),
    ('dds', 'hub_customer', 'hk', 'varchar(64)', 'NO'),
    ('dds', 'hub_customer', 'custkey', 'bigint', 'NO'),
    ('dds', 'hub_customer', 'load_dts', 'timestamp(6) with time zone', 'NO'),
    ('dds', 'hub_customer', 'record_source', 'varchar(64)', 'NO'),
    ('dds', 'hub_customer', 'run_id', 'varchar(36)', 'NO'),
    ('dds', 'hub_nation', 'hk', 'varchar(64)', 'NO'),
    ('dds', 'hub_nation', 'nationkey', 'bigint', 'NO'),
    ('dds', 'hub_nation', 'load_dts', 'timestamp(6) with time zone', 'NO'),
    ('dds', 'hub_nation', 'record_source', 'varchar(64)', 'NO'),
    ('dds', 'hub_nation', 'run_id', 'varchar(36)', 'NO'),
    ('dds', 'hub_order', 'hk', 'varchar(64)', 'NO'),
    ('dds', 'hub_order', 'orderkey', 'bigint', 'NO'),
    ('dds', 'hub_order', 'load_dts', 'timestamp(6) with time zone', 'NO'),
    ('dds', 'hub_order', 'record_source', 'varchar(64)', 'NO'),
    ('dds', 'hub_order', 'run_id', 'varchar(36)', 'NO'),
    ('dds', 'hub_part', 'hk', 'varchar(64)', 'NO'),
    ('dds', 'hub_part', 'partkey', 'bigint', 'NO'),
    ('dds', 'hub_part', 'load_dts', 'timestamp(6) with time zone', 'NO'),
    ('dds', 'hub_part', 'record_source', 'varchar(64)', 'NO'),
    ('dds', 'hub_part', 'run_id', 'varchar(36)', 'NO'),
    ('dds', 'hub_region', 'hk', 'varchar(64)', 'NO'),
    ('dds', 'hub_region', 'regionkey', 'bigint', 'NO'),
    ('dds', 'hub_region', 'load_dts', 'timestamp(6) with time zone', 'NO'),
    ('dds', 'hub_region', 'record_source', 'varchar(64)', 'NO'),
    ('dds', 'hub_region', 'run_id', 'varchar(36)', 'NO'),
    ('dds', 'hub_supplier', 'hk', 'varchar(64)', 'NO'),
    ('dds', 'hub_supplier', 'suppkey', 'bigint', 'NO'),
    ('dds', 'hub_supplier', 'load_dts', 'timestamp(6) with time zone', 'NO'),
    ('dds', 'hub_supplier', 'record_source', 'varchar(64)', 'NO'),
    ('dds', 'hub_supplier', 'run_id', 'varchar(36)', 'NO'),
    ('dds', 'lnk_customer_nation', 'hk', 'varchar(64)', 'NO'),
    ('dds', 'lnk_customer_nation', 'customer_hk', 'varchar(64)', 'NO'),
    ('dds', 'lnk_customer_nation', 'nation_hk', 'varchar(64)', 'NO'),
    ('dds', 'lnk_customer_nation', 'load_dts', 'timestamp(6) with time zone', 'NO'),
    ('dds', 'lnk_customer_nation', 'record_source', 'varchar(64)', 'NO'),
    ('dds', 'lnk_customer_nation', 'run_id', 'varchar(36)', 'NO'),
    ('dds', 'lnk_lineitem', 'hk', 'varchar(64)', 'NO'),
    ('dds', 'lnk_lineitem', 'order_hk', 'varchar(64)', 'NO'),
    ('dds', 'lnk_lineitem', 'part_hk', 'varchar(64)', 'NO'),
    ('dds', 'lnk_lineitem', 'supplier_hk', 'varchar(64)', 'NO'),
    ('dds', 'lnk_lineitem', 'linenumber', 'integer', 'NO'),
    ('dds', 'lnk_lineitem', 'load_dts', 'timestamp(6) with time zone', 'NO'),
    ('dds', 'lnk_lineitem', 'record_source', 'varchar(64)', 'NO'),
    ('dds', 'lnk_lineitem', 'run_id', 'varchar(36)', 'NO'),
    ('dds', 'lnk_nation_region', 'hk', 'varchar(64)', 'NO'),
    ('dds', 'lnk_nation_region', 'nation_hk', 'varchar(64)', 'NO'),
    ('dds', 'lnk_nation_region', 'region_hk', 'varchar(64)', 'NO'),
    ('dds', 'lnk_nation_region', 'load_dts', 'timestamp(6) with time zone', 'NO'),
    ('dds', 'lnk_nation_region', 'record_source', 'varchar(64)', 'NO'),
    ('dds', 'lnk_nation_region', 'run_id', 'varchar(36)', 'NO'),
    ('dds', 'lnk_order_customer', 'hk', 'varchar(64)', 'NO'),
    ('dds', 'lnk_order_customer', 'order_hk', 'varchar(64)', 'NO'),
    ('dds', 'lnk_order_customer', 'customer_hk', 'varchar(64)', 'NO'),
    ('dds', 'lnk_order_customer', 'load_dts', 'timestamp(6) with time zone', 'NO'),
    ('dds', 'lnk_order_customer', 'record_source', 'varchar(64)', 'NO'),
    ('dds', 'lnk_order_customer', 'run_id', 'varchar(36)', 'NO'),
    ('dds', 'lnk_part_supplier', 'hk', 'varchar(64)', 'NO'),
    ('dds', 'lnk_part_supplier', 'part_hk', 'varchar(64)', 'NO'),
    ('dds', 'lnk_part_supplier', 'supplier_hk', 'varchar(64)', 'NO'),
    ('dds', 'lnk_part_supplier', 'load_dts', 'timestamp(6) with time zone', 'NO'),
    ('dds', 'lnk_part_supplier', 'record_source', 'varchar(64)', 'NO'),
    ('dds', 'lnk_part_supplier', 'run_id', 'varchar(36)', 'NO'),
    ('dds', 'lnk_supplier_nation', 'hk', 'varchar(64)', 'NO'),
    ('dds', 'lnk_supplier_nation', 'supplier_hk', 'varchar(64)', 'NO'),
    ('dds', 'lnk_supplier_nation', 'nation_hk', 'varchar(64)', 'NO'),
    ('dds', 'lnk_supplier_nation', 'load_dts', 'timestamp(6) with time zone', 'NO'),
    ('dds', 'lnk_supplier_nation', 'record_source', 'varchar(64)', 'NO'),
    ('dds', 'lnk_supplier_nation', 'run_id', 'varchar(36)', 'NO'),
    ('dds', 'sat_customer', 'parent_hk', 'varchar(64)', 'NO'),
    ('dds', 'sat_customer', 'hashdiff', 'varchar(64)', 'NO'),
    ('dds', 'sat_customer', 'name', 'varchar', 'NO'),
    ('dds', 'sat_customer', 'address', 'varchar', 'NO'),
    ('dds', 'sat_customer', 'phone', 'varchar', 'NO'),
    ('dds', 'sat_customer', 'acctbal', 'decimal(18,2)', 'NO'),
    ('dds', 'sat_customer', 'mktsegment', 'varchar', 'NO'),
    ('dds', 'sat_customer', 'comment', 'varchar', 'YES'),
    ('dds', 'sat_customer', 'load_dts', 'timestamp(6) with time zone', 'NO'),
    ('dds', 'sat_customer', 'record_source', 'varchar(64)', 'NO'),
    ('dds', 'sat_customer', 'run_id', 'varchar(36)', 'NO'),
    ('dds', 'sat_lineitem', 'parent_hk', 'varchar(64)', 'NO'),
    ('dds', 'sat_lineitem', 'hashdiff', 'varchar(64)', 'NO'),
    ('dds', 'sat_lineitem', 'quantity', 'decimal(18,2)', 'NO'),
    ('dds', 'sat_lineitem', 'extendedprice', 'decimal(18,2)', 'NO'),
    ('dds', 'sat_lineitem', 'discount', 'decimal(18,2)', 'NO'),
    ('dds', 'sat_lineitem', 'tax', 'decimal(18,2)', 'NO'),
    ('dds', 'sat_lineitem', 'returnflag', 'varchar', 'NO'),
    ('dds', 'sat_lineitem', 'linestatus', 'varchar', 'NO'),
    ('dds', 'sat_lineitem', 'shipdate', 'date', 'NO'),
    ('dds', 'sat_lineitem', 'commitdate', 'date', 'NO'),
    ('dds', 'sat_lineitem', 'receiptdate', 'date', 'NO'),
    ('dds', 'sat_lineitem', 'shipinstruct', 'varchar', 'NO'),
    ('dds', 'sat_lineitem', 'shipmode', 'varchar', 'NO'),
    ('dds', 'sat_lineitem', 'comment', 'varchar', 'YES'),
    ('dds', 'sat_lineitem', 'load_dts', 'timestamp(6) with time zone', 'NO'),
    ('dds', 'sat_lineitem', 'record_source', 'varchar(64)', 'NO'),
    ('dds', 'sat_lineitem', 'run_id', 'varchar(36)', 'NO'),
    ('dds', 'sat_nation', 'parent_hk', 'varchar(64)', 'NO'),
    ('dds', 'sat_nation', 'hashdiff', 'varchar(64)', 'NO'),
    ('dds', 'sat_nation', 'name', 'varchar', 'NO'),
    ('dds', 'sat_nation', 'comment', 'varchar', 'YES'),
    ('dds', 'sat_nation', 'load_dts', 'timestamp(6) with time zone', 'NO'),
    ('dds', 'sat_nation', 'record_source', 'varchar(64)', 'NO'),
    ('dds', 'sat_nation', 'run_id', 'varchar(36)', 'NO'),
    ('dds', 'sat_order', 'parent_hk', 'varchar(64)', 'NO'),
    ('dds', 'sat_order', 'hashdiff', 'varchar(64)', 'NO'),
    ('dds', 'sat_order', 'orderstatus', 'varchar', 'NO'),
    ('dds', 'sat_order', 'totalprice', 'decimal(18,2)', 'NO'),
    ('dds', 'sat_order', 'orderdate', 'date', 'NO'),
    ('dds', 'sat_order', 'orderpriority', 'varchar', 'NO'),
    ('dds', 'sat_order', 'clerk', 'varchar', 'NO'),
    ('dds', 'sat_order', 'shippriority', 'integer', 'NO'),
    ('dds', 'sat_order', 'comment', 'varchar', 'YES'),
    ('dds', 'sat_order', 'load_dts', 'timestamp(6) with time zone', 'NO'),
    ('dds', 'sat_order', 'record_source', 'varchar(64)', 'NO'),
    ('dds', 'sat_order', 'run_id', 'varchar(36)', 'NO'),
    ('dds', 'sat_part', 'parent_hk', 'varchar(64)', 'NO'),
    ('dds', 'sat_part', 'hashdiff', 'varchar(64)', 'NO'),
    ('dds', 'sat_part', 'name', 'varchar', 'NO'),
    ('dds', 'sat_part', 'mfgr', 'varchar', 'NO'),
    ('dds', 'sat_part', 'brand', 'varchar', 'NO'),
    ('dds', 'sat_part', 'type', 'varchar', 'NO'),
    ('dds', 'sat_part', 'size', 'integer', 'NO'),
    ('dds', 'sat_part', 'container', 'varchar', 'NO'),
    ('dds', 'sat_part', 'retailprice', 'decimal(18,2)', 'NO'),
    ('dds', 'sat_part', 'comment', 'varchar', 'YES'),
    ('dds', 'sat_part', 'load_dts', 'timestamp(6) with time zone', 'NO'),
    ('dds', 'sat_part', 'record_source', 'varchar(64)', 'NO'),
    ('dds', 'sat_part', 'run_id', 'varchar(36)', 'NO'),
    ('dds', 'sat_partsupp', 'parent_hk', 'varchar(64)', 'NO'),
    ('dds', 'sat_partsupp', 'hashdiff', 'varchar(64)', 'NO'),
    ('dds', 'sat_partsupp', 'availqty', 'integer', 'NO'),
    ('dds', 'sat_partsupp', 'supplycost', 'decimal(18,2)', 'NO'),
    ('dds', 'sat_partsupp', 'comment', 'varchar', 'YES'),
    ('dds', 'sat_partsupp', 'load_dts', 'timestamp(6) with time zone', 'NO'),
    ('dds', 'sat_partsupp', 'record_source', 'varchar(64)', 'NO'),
    ('dds', 'sat_partsupp', 'run_id', 'varchar(36)', 'NO'),
    ('dds', 'sat_region', 'parent_hk', 'varchar(64)', 'NO'),
    ('dds', 'sat_region', 'hashdiff', 'varchar(64)', 'NO'),
    ('dds', 'sat_region', 'name', 'varchar', 'NO'),
    ('dds', 'sat_region', 'comment', 'varchar', 'YES'),
    ('dds', 'sat_region', 'load_dts', 'timestamp(6) with time zone', 'NO'),
    ('dds', 'sat_region', 'record_source', 'varchar(64)', 'NO'),
    ('dds', 'sat_region', 'run_id', 'varchar(36)', 'NO'),
    ('dds', 'sat_supplier', 'parent_hk', 'varchar(64)', 'NO'),
    ('dds', 'sat_supplier', 'hashdiff', 'varchar(64)', 'NO'),
    ('dds', 'sat_supplier', 'name', 'varchar', 'NO'),
    ('dds', 'sat_supplier', 'address', 'varchar', 'NO'),
    ('dds', 'sat_supplier', 'phone', 'varchar', 'NO'),
    ('dds', 'sat_supplier', 'acctbal', 'decimal(18,2)', 'NO'),
    ('dds', 'sat_supplier', 'comment', 'varchar', 'YES'),
    ('dds', 'sat_supplier', 'load_dts', 'timestamp(6) with time zone', 'NO'),
    ('dds', 'sat_supplier', 'record_source', 'varchar(64)', 'NO'),
    ('dds', 'sat_supplier', 'run_id', 'varchar(36)', 'NO'),
    ('stg', 'customer', 'custkey', 'bigint', 'NO'),
    ('stg', 'customer', 'name', 'varchar(25)', 'NO'),
    ('stg', 'customer', 'address', 'varchar(40)', 'NO'),
    ('stg', 'customer', 'nationkey', 'bigint', 'NO'),
    ('stg', 'customer', 'phone', 'varchar(15)', 'NO'),
    ('stg', 'customer', 'acctbal', 'double', 'NO'),
    ('stg', 'customer', 'mktsegment', 'varchar(10)', 'NO'),
    ('stg', 'customer', 'comment', 'varchar(117)', 'YES'),
    ('stg', 'lineitem', 'orderkey', 'bigint', 'NO'),
    ('stg', 'lineitem', 'partkey', 'bigint', 'NO'),
    ('stg', 'lineitem', 'suppkey', 'bigint', 'NO'),
    ('stg', 'lineitem', 'linenumber', 'integer', 'NO'),
    ('stg', 'lineitem', 'quantity', 'double', 'NO'),
    ('stg', 'lineitem', 'extendedprice', 'double', 'NO'),
    ('stg', 'lineitem', 'discount', 'double', 'NO'),
    ('stg', 'lineitem', 'tax', 'double', 'NO'),
    ('stg', 'lineitem', 'returnflag', 'varchar(1)', 'NO'),
    ('stg', 'lineitem', 'linestatus', 'varchar(1)', 'NO'),
    ('stg', 'lineitem', 'shipdate', 'date', 'NO'),
    ('stg', 'lineitem', 'commitdate', 'date', 'NO'),
    ('stg', 'lineitem', 'receiptdate', 'date', 'NO'),
    ('stg', 'lineitem', 'shipinstruct', 'varchar(25)', 'NO'),
    ('stg', 'lineitem', 'shipmode', 'varchar(10)', 'NO'),
    ('stg', 'lineitem', 'comment', 'varchar(44)', 'YES'),
    ('stg', 'nation', 'nationkey', 'bigint', 'NO'),
    ('stg', 'nation', 'name', 'varchar(25)', 'NO'),
    ('stg', 'nation', 'regionkey', 'bigint', 'NO'),
    ('stg', 'nation', 'comment', 'varchar(152)', 'YES'),
    ('stg', 'orders', 'orderkey', 'bigint', 'NO'),
    ('stg', 'orders', 'custkey', 'bigint', 'NO'),
    ('stg', 'orders', 'orderstatus', 'varchar(1)', 'NO'),
    ('stg', 'orders', 'totalprice', 'double', 'NO'),
    ('stg', 'orders', 'orderdate', 'date', 'NO'),
    ('stg', 'orders', 'orderpriority', 'varchar(15)', 'NO'),
    ('stg', 'orders', 'clerk', 'varchar(15)', 'NO'),
    ('stg', 'orders', 'shippriority', 'integer', 'NO'),
    ('stg', 'orders', 'comment', 'varchar(79)', 'YES'),
    ('stg', 'part', 'partkey', 'bigint', 'NO'),
    ('stg', 'part', 'name', 'varchar(55)', 'NO'),
    ('stg', 'part', 'mfgr', 'varchar(25)', 'NO'),
    ('stg', 'part', 'brand', 'varchar(10)', 'NO'),
    ('stg', 'part', 'type', 'varchar(25)', 'NO'),
    ('stg', 'part', 'size', 'integer', 'NO'),
    ('stg', 'part', 'container', 'varchar(10)', 'NO'),
    ('stg', 'part', 'retailprice', 'double', 'NO'),
    ('stg', 'part', 'comment', 'varchar(23)', 'YES'),
    ('stg', 'partsupp', 'partkey', 'bigint', 'NO'),
    ('stg', 'partsupp', 'suppkey', 'bigint', 'NO'),
    ('stg', 'partsupp', 'availqty', 'integer', 'NO'),
    ('stg', 'partsupp', 'supplycost', 'double', 'NO'),
    ('stg', 'partsupp', 'comment', 'varchar(199)', 'YES'),
    ('stg', 'region', 'regionkey', 'bigint', 'NO'),
    ('stg', 'region', 'name', 'varchar(25)', 'NO'),
    ('stg', 'region', 'comment', 'varchar(152)', 'YES'),
    ('stg', 'run_context', 'load_mode', 'varchar(4)', 'NO'),
    ('stg', 'run_context', 'batch_date', 'date', 'YES'),
    ('stg', 'run_context', 'load_dts', 'timestamp(6) with time zone', 'NO'),
    ('stg', 'run_context', 'run_id', 'varchar(36)', 'NO'),
    ('stg', 'supplier', 'suppkey', 'bigint', 'NO'),
    ('stg', 'supplier', 'name', 'varchar(25)', 'NO'),
    ('stg', 'supplier', 'address', 'varchar(40)', 'NO'),
    ('stg', 'supplier', 'nationkey', 'bigint', 'NO'),
    ('stg', 'supplier', 'phone', 'varchar(15)', 'NO'),
    ('stg', 'supplier', 'acctbal', 'double', 'NO'),
    ('stg', 'supplier', 'comment', 'varchar(101)', 'YES')
  ) AS t(table_schema, table_name, column_name, data_type, is_nullable)
),
actual AS (
  SELECT table_schema, table_name, column_name, data_type, is_nullable
  FROM postgresql.information_schema.columns
  WHERE table_schema IN ('stg', 'dds', 'audit')
),
diff AS (
  SELECT * FROM expected EXCEPT ALL SELECT * FROM actual
  UNION ALL
  SELECT * FROM actual EXCEPT ALL SELECT * FROM expected
)
SELECT CAST(MIN(CASE WHEN cnt = 0 THEN '1' ELSE 'SCHEMA MISMATCH' END) AS BIGINT)
FROM (SELECT count(*) AS cnt FROM diff) t;

-- ==== sql/20_batch/10_parameters.sql ====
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

-- ==== sql/20_batch/20_validate_parameters.sql ====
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

-- ==== sql/20_batch/30_start_run.sql ====
INSERT INTO postgresql.audit.run_events
  (run_id, event, object_name, rows_read, rows_inserted, rows_rejected, event_dts, details, load_mode, batch_date)
SELECT run_id, 'STARTED', 'run', NULL, NULL, NULL,
       current_timestamp(6), 'Пакет принят к исполнению', load_mode, batch_date
FROM postgresql.stg.run_context;

-- ==== sql/30_stage/10_clear_staging.sql ====
-- Staging содержит только текущий пакет. DDS не очищается.
TRUNCATE TABLE postgresql.stg.orders;
TRUNCATE TABLE postgresql.stg.lineitem;
TRUNCATE TABLE postgresql.stg.customer;
TRUNCATE TABLE postgresql.stg.partsupp;
TRUNCATE TABLE postgresql.stg.part;
TRUNCATE TABLE postgresql.stg.supplier;
TRUNCATE TABLE postgresql.stg.nation;
TRUNCATE TABLE postgresql.stg.region;

-- ==== sql/30_stage/20_load_orders.sql ====
-- DAY: только заказы выбранной даты. FULL: все заказы.
INSERT INTO postgresql.stg.orders
  (orderkey, custkey, orderstatus, totalprice, orderdate, orderpriority, clerk, shippriority, comment)
SELECT orderkey, custkey, orderstatus, totalprice, orderdate, orderpriority, clerk, shippriority, comment
FROM tpch.tiny.orders
WHERE (SELECT load_mode FROM postgresql.stg.run_context) = 'FULL'
   OR orderdate = (SELECT batch_date FROM postgresql.stg.run_context);

-- ==== sql/30_stage/21_load_lineitem.sql ====
-- Все позиции выбранных заказов, независимо от дат отгрузки.
INSERT INTO postgresql.stg.lineitem
  (orderkey, partkey, suppkey, linenumber, quantity, extendedprice, discount, tax,
   returnflag, linestatus, shipdate, commitdate, receiptdate, shipinstruct, shipmode, comment)
SELECT orderkey, partkey, suppkey, linenumber, quantity, extendedprice, discount, tax,
       returnflag, linestatus, shipdate, commitdate, receiptdate, shipinstruct, shipmode, comment
FROM tpch.tiny.lineitem
WHERE (SELECT load_mode FROM postgresql.stg.run_context) = 'FULL'
   OR orderkey IN (SELECT orderkey FROM postgresql.stg.orders);

-- ==== sql/30_stage/22_load_customer.sql ====
-- Клиенты выбранных заказов; в FULL — все, включая клиентов без заказов.
INSERT INTO postgresql.stg.customer
  (custkey, name, address, nationkey, phone, acctbal, mktsegment, comment)
SELECT custkey, name, address, nationkey, phone, acctbal, mktsegment, comment
FROM tpch.tiny.customer
WHERE (SELECT load_mode FROM postgresql.stg.run_context) = 'FULL'
   OR custkey IN (SELECT custkey FROM postgresql.stg.orders);

-- ==== sql/30_stage/23_load_partsupp.sql ====
-- Только реально встреченные пары (partkey, suppkey), а не два независимых IN.
INSERT INTO postgresql.stg.partsupp
  (partkey, suppkey, availqty, supplycost, comment)
SELECT ps.partkey, ps.suppkey, ps.availqty, ps.supplycost, ps.comment
FROM tpch.tiny.partsupp ps
WHERE (SELECT load_mode FROM postgresql.stg.run_context) = 'FULL'
   OR EXISTS (
       SELECT 1 FROM postgresql.stg.lineitem l
       WHERE l.partkey = ps.partkey AND l.suppkey = ps.suppkey
   );

-- ==== sql/30_stage/24_load_part.sql ====
-- Детали, встреченные в позициях выбранных заказов; в FULL — все.
INSERT INTO postgresql.stg.part
  (partkey, name, mfgr, brand, type, size, container, retailprice, comment)
SELECT p.partkey, p.name, p.mfgr, p.brand, p.type, p.size, p.container, p.retailprice, p.comment
FROM tpch.tiny.part p
WHERE (SELECT load_mode FROM postgresql.stg.run_context) = 'FULL'
   OR EXISTS (SELECT 1 FROM postgresql.stg.lineitem l WHERE l.partkey = p.partkey);

-- ==== sql/30_stage/25_load_supplier.sql ====
-- Поставщики, встреченные в позициях выбранных заказов; в FULL — все.
INSERT INTO postgresql.stg.supplier
  (suppkey, name, address, nationkey, phone, acctbal, comment)
SELECT s.suppkey, s.name, s.address, s.nationkey, s.phone, s.acctbal, s.comment
FROM tpch.tiny.supplier s
WHERE (SELECT load_mode FROM postgresql.stg.run_context) = 'FULL'
   OR EXISTS (SELECT 1 FROM postgresql.stg.lineitem l WHERE l.suppkey = s.suppkey);

-- ==== sql/30_stage/26_load_nation.sql ====
-- Объединение стран клиентов и поставщиков пакета; в FULL — все.
INSERT INTO postgresql.stg.nation
  (nationkey, name, regionkey, comment)
SELECT n.nationkey, n.name, n.regionkey, n.comment
FROM tpch.tiny.nation n
WHERE (SELECT load_mode FROM postgresql.stg.run_context) = 'FULL'
   OR n.nationkey IN (
       SELECT nationkey FROM postgresql.stg.customer
       UNION
       SELECT nationkey FROM postgresql.stg.supplier
   );

-- ==== sql/30_stage/27_load_region.sql ====
-- Регионы выбранных стран; в FULL — все.
INSERT INTO postgresql.stg.region
  (regionkey, name, comment)
SELECT r.regionkey, r.name, r.comment
FROM tpch.tiny.region r
WHERE (SELECT load_mode FROM postgresql.stg.run_context) = 'FULL'
   OR r.regionkey IN (SELECT regionkey FROM postgresql.stg.nation);

-- ==== sql/30_stage/28_audit_staging.sql ====
INSERT INTO postgresql.audit.run_events
SELECT rc.run_id, 'STAGING_LOADED', 'stg.region',
       (SELECT count(*) FROM postgresql.stg.region),
       (SELECT count(*) FROM postgresql.stg.region), 0,
       current_timestamp(6), NULL, rc.load_mode, rc.batch_date
FROM postgresql.stg.run_context rc;
INSERT INTO postgresql.audit.run_events
SELECT rc.run_id, 'STAGING_LOADED', 'stg.nation',
       (SELECT count(*) FROM postgresql.stg.nation),
       (SELECT count(*) FROM postgresql.stg.nation), 0,
       current_timestamp(6), NULL, rc.load_mode, rc.batch_date
FROM postgresql.stg.run_context rc;
INSERT INTO postgresql.audit.run_events
SELECT rc.run_id, 'STAGING_LOADED', 'stg.customer',
       (SELECT count(*) FROM postgresql.stg.customer),
       (SELECT count(*) FROM postgresql.stg.customer), 0,
       current_timestamp(6), NULL, rc.load_mode, rc.batch_date
FROM postgresql.stg.run_context rc;
INSERT INTO postgresql.audit.run_events
SELECT rc.run_id, 'STAGING_LOADED', 'stg.supplier',
       (SELECT count(*) FROM postgresql.stg.supplier),
       (SELECT count(*) FROM postgresql.stg.supplier), 0,
       current_timestamp(6), NULL, rc.load_mode, rc.batch_date
FROM postgresql.stg.run_context rc;
INSERT INTO postgresql.audit.run_events
SELECT rc.run_id, 'STAGING_LOADED', 'stg.part',
       (SELECT count(*) FROM postgresql.stg.part),
       (SELECT count(*) FROM postgresql.stg.part), 0,
       current_timestamp(6), NULL, rc.load_mode, rc.batch_date
FROM postgresql.stg.run_context rc;
INSERT INTO postgresql.audit.run_events
SELECT rc.run_id, 'STAGING_LOADED', 'stg.partsupp',
       (SELECT count(*) FROM postgresql.stg.partsupp),
       (SELECT count(*) FROM postgresql.stg.partsupp), 0,
       current_timestamp(6), NULL, rc.load_mode, rc.batch_date
FROM postgresql.stg.run_context rc;
INSERT INTO postgresql.audit.run_events
SELECT rc.run_id, 'STAGING_LOADED', 'stg.orders',
       (SELECT count(*) FROM postgresql.stg.orders),
       (SELECT count(*) FROM postgresql.stg.orders), 0,
       current_timestamp(6), NULL, rc.load_mode, rc.batch_date
FROM postgresql.stg.run_context rc;
INSERT INTO postgresql.audit.run_events
SELECT rc.run_id, 'STAGING_LOADED', 'stg.lineitem',
       (SELECT count(*) FROM postgresql.stg.lineitem),
       (SELECT count(*) FROM postgresql.stg.lineitem), 0,
       current_timestamp(6), NULL, rc.load_mode, rc.batch_date
FROM postgresql.stg.run_context rc;

-- ==== sql/30_stage/30_validate_staging.sql ====
-- Проверки входа. Все нарушения сначала попадают в audit.rejects,
-- затем guard останавливает пакет до первой записи DDS.
-- 1. NULL в ключах.
INSERT INTO postgresql.audit.rejects
SELECT rc.run_id, 'STAGING_VALIDATION', 'region', COALESCE(CAST(r.regionkey AS varchar), 'NULL'),
       'NULL in key', current_timestamp(6)
FROM postgresql.stg.region r CROSS JOIN postgresql.stg.run_context rc
WHERE r.regionkey IS NULL;

INSERT INTO postgresql.audit.rejects
SELECT rc.run_id, 'STAGING_VALIDATION', 'nation',
       concat(COALESCE(CAST(n.nationkey AS varchar), 'NULL'), ',', COALESCE(CAST(n.regionkey AS varchar), 'NULL')),
       'NULL in key', current_timestamp(6)
FROM postgresql.stg.nation n CROSS JOIN postgresql.stg.run_context rc
WHERE n.nationkey IS NULL OR n.regionkey IS NULL;

INSERT INTO postgresql.audit.rejects
SELECT rc.run_id, 'STAGING_VALIDATION', 'customer',
       concat(COALESCE(CAST(c.custkey AS varchar), 'NULL'), ',', COALESCE(CAST(c.nationkey AS varchar), 'NULL')),
       'NULL in key', current_timestamp(6)
FROM postgresql.stg.customer c CROSS JOIN postgresql.stg.run_context rc
WHERE c.custkey IS NULL OR c.nationkey IS NULL;

INSERT INTO postgresql.audit.rejects
SELECT rc.run_id, 'STAGING_VALIDATION', 'supplier',
       concat(COALESCE(CAST(s.suppkey AS varchar), 'NULL'), ',', COALESCE(CAST(s.nationkey AS varchar), 'NULL')),
       'NULL in key', current_timestamp(6)
FROM postgresql.stg.supplier s CROSS JOIN postgresql.stg.run_context rc
WHERE s.suppkey IS NULL OR s.nationkey IS NULL;

INSERT INTO postgresql.audit.rejects
SELECT rc.run_id, 'STAGING_VALIDATION', 'part', COALESCE(CAST(p.partkey AS varchar), 'NULL'),
       'NULL in key', current_timestamp(6)
FROM postgresql.stg.part p CROSS JOIN postgresql.stg.run_context rc
WHERE p.partkey IS NULL;

INSERT INTO postgresql.audit.rejects
SELECT rc.run_id, 'STAGING_VALIDATION', 'partsupp',
       concat(COALESCE(CAST(ps.partkey AS varchar), 'NULL'), ',', COALESCE(CAST(ps.suppkey AS varchar), 'NULL')),
       'NULL in key', current_timestamp(6)
FROM postgresql.stg.partsupp ps CROSS JOIN postgresql.stg.run_context rc
WHERE ps.partkey IS NULL OR ps.suppkey IS NULL;

INSERT INTO postgresql.audit.rejects
SELECT rc.run_id, 'STAGING_VALIDATION', 'orders',
       concat(COALESCE(CAST(o.orderkey AS varchar), 'NULL'), ',', COALESCE(CAST(o.custkey AS varchar), 'NULL')),
       'NULL in key', current_timestamp(6)
FROM postgresql.stg.orders o CROSS JOIN postgresql.stg.run_context rc
WHERE o.orderkey IS NULL OR o.custkey IS NULL;

INSERT INTO postgresql.audit.rejects
SELECT rc.run_id, 'STAGING_VALIDATION', 'lineitem',
       concat(COALESCE(CAST(l.orderkey AS varchar), 'NULL'), ',', COALESCE(CAST(l.partkey AS varchar), 'NULL'),
              ',', COALESCE(CAST(l.suppkey AS varchar), 'NULL'), ',', COALESCE(CAST(l.linenumber AS varchar), 'NULL')),
       'NULL in key', current_timestamp(6)
FROM postgresql.stg.lineitem l CROSS JOIN postgresql.stg.run_context rc
WHERE l.orderkey IS NULL OR l.partkey IS NULL OR l.suppkey IS NULL OR l.linenumber IS NULL;
-- 2. Дубли бизнес-ключей.
INSERT INTO postgresql.audit.rejects
SELECT rc.run_id, 'STAGING_VALIDATION', 'region', CAST(d.regionkey AS varchar),
       'duplicate business key', current_timestamp(6)
FROM (SELECT regionkey FROM postgresql.stg.region GROUP BY regionkey HAVING count(*) > 1) d
CROSS JOIN postgresql.stg.run_context rc;

INSERT INTO postgresql.audit.rejects
SELECT rc.run_id, 'STAGING_VALIDATION', 'nation', CAST(d.nationkey AS varchar),
       'duplicate business key', current_timestamp(6)
FROM (SELECT nationkey FROM postgresql.stg.nation GROUP BY nationkey HAVING count(*) > 1) d
CROSS JOIN postgresql.stg.run_context rc;

INSERT INTO postgresql.audit.rejects
SELECT rc.run_id, 'STAGING_VALIDATION', 'customer', CAST(d.custkey AS varchar),
       'duplicate business key', current_timestamp(6)
FROM (SELECT custkey FROM postgresql.stg.customer GROUP BY custkey HAVING count(*) > 1) d
CROSS JOIN postgresql.stg.run_context rc;

INSERT INTO postgresql.audit.rejects
SELECT rc.run_id, 'STAGING_VALIDATION', 'supplier', CAST(d.suppkey AS varchar),
       'duplicate business key', current_timestamp(6)
FROM (SELECT suppkey FROM postgresql.stg.supplier GROUP BY suppkey HAVING count(*) > 1) d
CROSS JOIN postgresql.stg.run_context rc;

INSERT INTO postgresql.audit.rejects
SELECT rc.run_id, 'STAGING_VALIDATION', 'part', CAST(d.partkey AS varchar),
       'duplicate business key', current_timestamp(6)
FROM (SELECT partkey FROM postgresql.stg.part GROUP BY partkey HAVING count(*) > 1) d
CROSS JOIN postgresql.stg.run_context rc;

INSERT INTO postgresql.audit.rejects
SELECT rc.run_id, 'STAGING_VALIDATION', 'partsupp',
       concat(CAST(d.partkey AS varchar), ',', CAST(d.suppkey AS varchar)),
       'duplicate business key', current_timestamp(6)
FROM (SELECT partkey, suppkey FROM postgresql.stg.partsupp
      GROUP BY partkey, suppkey HAVING count(*) > 1) d
CROSS JOIN postgresql.stg.run_context rc;

INSERT INTO postgresql.audit.rejects
SELECT rc.run_id, 'STAGING_VALIDATION', 'orders', CAST(d.orderkey AS varchar),
       'duplicate business key', current_timestamp(6)
FROM (SELECT orderkey FROM postgresql.stg.orders GROUP BY orderkey HAVING count(*) > 1) d
CROSS JOIN postgresql.stg.run_context rc;

INSERT INTO postgresql.audit.rejects
SELECT rc.run_id, 'STAGING_VALIDATION', 'lineitem',
       concat(CAST(d.orderkey AS varchar), ',', CAST(d.linenumber AS varchar)),
       'duplicate business key', current_timestamp(6)
FROM (SELECT orderkey, linenumber FROM postgresql.stg.lineitem
      GROUP BY orderkey, linenumber HAVING count(*) > 1) d
CROSS JOIN postgresql.stg.run_context rc;
-- 3. Коллизии hk: одинаковый хеш у разных наборов идентификаторов.
INSERT INTO postgresql.audit.rejects
SELECT rc.run_id, 'STAGING_VALIDATION', 'region', CAST(min(d.regionkey) AS varchar),
       'hash collision', current_timestamp(6)
FROM (
  SELECT regionkey,
         lower(to_hex(sha256(to_utf8(concat(
           CAST(length(to_utf8('v1')) AS varchar), ':', 'v1',
           CAST(length(to_utf8('tpch.tiny')) AS varchar), ':', 'tpch.tiny',
           CAST(length(to_utf8('hub_region')) AS varchar), ':', 'hub_region',
           CAST(length(to_utf8(CAST(regionkey AS varchar))) AS varchar), ':', CAST(regionkey AS varchar)
         ))))) AS hk
  FROM postgresql.stg.region WHERE regionkey IS NOT NULL
) d CROSS JOIN postgresql.stg.run_context rc
GROUP BY rc.run_id, d.hk HAVING count(*) > 1;

INSERT INTO postgresql.audit.rejects
SELECT rc.run_id, 'STAGING_VALIDATION', 'nation', CAST(min(d.nationkey) AS varchar),
       'hash collision', current_timestamp(6)
FROM (
  SELECT nationkey,
         lower(to_hex(sha256(to_utf8(concat(
           CAST(length(to_utf8('v1')) AS varchar), ':', 'v1',
           CAST(length(to_utf8('tpch.tiny')) AS varchar), ':', 'tpch.tiny',
           CAST(length(to_utf8('hub_nation')) AS varchar), ':', 'hub_nation',
           CAST(length(to_utf8(CAST(nationkey AS varchar))) AS varchar), ':', CAST(nationkey AS varchar)
         ))))) AS hk
  FROM postgresql.stg.nation WHERE nationkey IS NOT NULL
) d CROSS JOIN postgresql.stg.run_context rc
GROUP BY rc.run_id, d.hk HAVING count(*) > 1;

INSERT INTO postgresql.audit.rejects
SELECT rc.run_id, 'STAGING_VALIDATION', 'customer', CAST(min(d.custkey) AS varchar),
       'hash collision', current_timestamp(6)
FROM (
  SELECT custkey,
         lower(to_hex(sha256(to_utf8(concat(
           CAST(length(to_utf8('v1')) AS varchar), ':', 'v1',
           CAST(length(to_utf8('tpch.tiny')) AS varchar), ':', 'tpch.tiny',
           CAST(length(to_utf8('hub_customer')) AS varchar), ':', 'hub_customer',
           CAST(length(to_utf8(CAST(custkey AS varchar))) AS varchar), ':', CAST(custkey AS varchar)
         ))))) AS hk
  FROM postgresql.stg.customer WHERE custkey IS NOT NULL
) d CROSS JOIN postgresql.stg.run_context rc
GROUP BY rc.run_id, d.hk HAVING count(*) > 1;

INSERT INTO postgresql.audit.rejects
SELECT rc.run_id, 'STAGING_VALIDATION', 'supplier', CAST(min(d.suppkey) AS varchar),
       'hash collision', current_timestamp(6)
FROM (
  SELECT suppkey,
         lower(to_hex(sha256(to_utf8(concat(
           CAST(length(to_utf8('v1')) AS varchar), ':', 'v1',
           CAST(length(to_utf8('tpch.tiny')) AS varchar), ':', 'tpch.tiny',
           CAST(length(to_utf8('hub_supplier')) AS varchar), ':', 'hub_supplier',
           CAST(length(to_utf8(CAST(suppkey AS varchar))) AS varchar), ':', CAST(suppkey AS varchar)
         ))))) AS hk
  FROM postgresql.stg.supplier WHERE suppkey IS NOT NULL
) d CROSS JOIN postgresql.stg.run_context rc
GROUP BY rc.run_id, d.hk HAVING count(*) > 1;

INSERT INTO postgresql.audit.rejects
SELECT rc.run_id, 'STAGING_VALIDATION', 'part', CAST(min(d.partkey) AS varchar),
       'hash collision', current_timestamp(6)
FROM (
  SELECT partkey,
         lower(to_hex(sha256(to_utf8(concat(
           CAST(length(to_utf8('v1')) AS varchar), ':', 'v1',
           CAST(length(to_utf8('tpch.tiny')) AS varchar), ':', 'tpch.tiny',
           CAST(length(to_utf8('hub_part')) AS varchar), ':', 'hub_part',
           CAST(length(to_utf8(CAST(partkey AS varchar))) AS varchar), ':', CAST(partkey AS varchar)
         ))))) AS hk
  FROM postgresql.stg.part WHERE partkey IS NOT NULL
) d CROSS JOIN postgresql.stg.run_context rc
GROUP BY rc.run_id, d.hk HAVING count(*) > 1;

INSERT INTO postgresql.audit.rejects
SELECT rc.run_id, 'STAGING_VALIDATION', 'orders', CAST(min(d.orderkey) AS varchar),
       'hash collision', current_timestamp(6)
FROM (
  SELECT orderkey,
         lower(to_hex(sha256(to_utf8(concat(
           CAST(length(to_utf8('v1')) AS varchar), ':', 'v1',
           CAST(length(to_utf8('tpch.tiny')) AS varchar), ':', 'tpch.tiny',
           CAST(length(to_utf8('hub_order')) AS varchar), ':', 'hub_order',
           CAST(length(to_utf8(CAST(orderkey AS varchar))) AS varchar), ':', CAST(orderkey AS varchar)
         ))))) AS hk
  FROM postgresql.stg.orders WHERE orderkey IS NOT NULL
) d CROSS JOIN postgresql.stg.run_context rc
GROUP BY rc.run_id, d.hk HAVING count(*) > 1;
INSERT INTO postgresql.audit.rejects
SELECT rc.run_id, 'STAGING_VALIDATION', 'partsupp',
       concat(CAST(min(d.partkey) AS varchar), ',', CAST(min(d.suppkey) AS varchar)),
       'hash collision', current_timestamp(6)
FROM (
  SELECT partkey, suppkey,
         lower(to_hex(sha256(to_utf8(concat(
           CAST(length(to_utf8('v1')) AS varchar), ':', 'v1',
           CAST(length(to_utf8('tpch.tiny')) AS varchar), ':', 'tpch.tiny',
           CAST(length(to_utf8('lnk_part_supplier')) AS varchar), ':', 'lnk_part_supplier',
           CAST(length(to_utf8(CAST(partkey AS varchar))) AS varchar), ':', CAST(partkey AS varchar),
           CAST(length(to_utf8(CAST(suppkey AS varchar))) AS varchar), ':', CAST(suppkey AS varchar)
         ))))) AS hk
  FROM postgresql.stg.partsupp WHERE partkey IS NOT NULL AND suppkey IS NOT NULL
) d CROSS JOIN postgresql.stg.run_context rc
GROUP BY rc.run_id, d.hk HAVING count(*) > 1;

INSERT INTO postgresql.audit.rejects
SELECT rc.run_id, 'STAGING_VALIDATION', 'lineitem',
       concat(CAST(min(d.orderkey) AS varchar), ',', CAST(min(d.linenumber) AS varchar)),
       'hash collision', current_timestamp(6)
FROM (
  SELECT orderkey, partkey, suppkey, linenumber,
         lower(to_hex(sha256(to_utf8(concat(
           CAST(length(to_utf8('v1')) AS varchar), ':', 'v1',
           CAST(length(to_utf8('tpch.tiny')) AS varchar), ':', 'tpch.tiny',
           CAST(length(to_utf8('lnk_lineitem')) AS varchar), ':', 'lnk_lineitem',
           CAST(length(to_utf8(CAST(orderkey AS varchar))) AS varchar), ':', CAST(orderkey AS varchar),
           CAST(length(to_utf8(CAST(partkey AS varchar))) AS varchar), ':', CAST(partkey AS varchar),
           CAST(length(to_utf8(CAST(suppkey AS varchar))) AS varchar), ':', CAST(suppkey AS varchar),
           CAST(length(to_utf8(CAST(linenumber AS varchar))) AS varchar), ':', CAST(linenumber AS varchar)
         ))))) AS hk
  FROM postgresql.stg.lineitem
  WHERE orderkey IS NOT NULL AND partkey IS NOT NULL AND suppkey IS NOT NULL AND linenumber IS NOT NULL
) d CROSS JOIN postgresql.stg.run_context rc
GROUP BY rc.run_id, d.hk HAVING count(*) > 1;
-- 4. Ссылочная целостность TPC-H 1.4.2.3.
INSERT INTO postgresql.audit.rejects
SELECT rc.run_id, 'STAGING_VALIDATION', 'lineitem',
       concat(CAST(l.orderkey AS varchar), ',', CAST(l.linenumber AS varchar)),
       'orderkey not in orders', current_timestamp(6)
FROM postgresql.stg.lineitem l CROSS JOIN postgresql.stg.run_context rc
WHERE NOT EXISTS (SELECT 1 FROM postgresql.stg.orders o WHERE o.orderkey = l.orderkey);

INSERT INTO postgresql.audit.rejects
SELECT rc.run_id, 'STAGING_VALIDATION', 'lineitem',
       concat(CAST(l.orderkey AS varchar), ',', CAST(l.linenumber AS varchar)),
       'partkey not in part', current_timestamp(6)
FROM postgresql.stg.lineitem l CROSS JOIN postgresql.stg.run_context rc
WHERE NOT EXISTS (SELECT 1 FROM postgresql.stg.part p WHERE p.partkey = l.partkey);

INSERT INTO postgresql.audit.rejects
SELECT rc.run_id, 'STAGING_VALIDATION', 'lineitem',
       concat(CAST(l.orderkey AS varchar), ',', CAST(l.linenumber AS varchar)),
       'suppkey not in supplier', current_timestamp(6)
FROM postgresql.stg.lineitem l CROSS JOIN postgresql.stg.run_context rc
WHERE NOT EXISTS (SELECT 1 FROM postgresql.stg.supplier s WHERE s.suppkey = l.suppkey);

INSERT INTO postgresql.audit.rejects
SELECT rc.run_id, 'STAGING_VALIDATION', 'lineitem',
       concat(CAST(l.orderkey AS varchar), ',', CAST(l.linenumber AS varchar)),
       'partkey,suppkey not in partsupp', current_timestamp(6)
FROM postgresql.stg.lineitem l CROSS JOIN postgresql.stg.run_context rc
WHERE NOT EXISTS (
  SELECT 1 FROM postgresql.stg.partsupp ps
  WHERE ps.partkey = l.partkey AND ps.suppkey = l.suppkey
);

INSERT INTO postgresql.audit.rejects
SELECT rc.run_id, 'STAGING_VALIDATION', 'partsupp',
       concat(CAST(ps.partkey AS varchar), ',', CAST(ps.suppkey AS varchar)),
       'partkey not in part', current_timestamp(6)
FROM postgresql.stg.partsupp ps CROSS JOIN postgresql.stg.run_context rc
WHERE NOT EXISTS (SELECT 1 FROM postgresql.stg.part p WHERE p.partkey = ps.partkey);

INSERT INTO postgresql.audit.rejects
SELECT rc.run_id, 'STAGING_VALIDATION', 'partsupp',
       concat(CAST(ps.partkey AS varchar), ',', CAST(ps.suppkey AS varchar)),
       'suppkey not in supplier', current_timestamp(6)
FROM postgresql.stg.partsupp ps CROSS JOIN postgresql.stg.run_context rc
WHERE NOT EXISTS (SELECT 1 FROM postgresql.stg.supplier s WHERE s.suppkey = ps.suppkey);

INSERT INTO postgresql.audit.rejects
SELECT rc.run_id, 'STAGING_VALIDATION', 'orders', CAST(o.orderkey AS varchar),
       'custkey not in customer', current_timestamp(6)
FROM postgresql.stg.orders o CROSS JOIN postgresql.stg.run_context rc
WHERE NOT EXISTS (SELECT 1 FROM postgresql.stg.customer c WHERE c.custkey = o.custkey);

INSERT INTO postgresql.audit.rejects
SELECT rc.run_id, 'STAGING_VALIDATION', 'customer', CAST(c.custkey AS varchar),
       'nationkey not in nation', current_timestamp(6)
FROM postgresql.stg.customer c CROSS JOIN postgresql.stg.run_context rc
WHERE NOT EXISTS (SELECT 1 FROM postgresql.stg.nation n WHERE n.nationkey = c.nationkey);

INSERT INTO postgresql.audit.rejects
SELECT rc.run_id, 'STAGING_VALIDATION', 'supplier', CAST(s.suppkey AS varchar),
       'nationkey not in nation', current_timestamp(6)
FROM postgresql.stg.supplier s CROSS JOIN postgresql.stg.run_context rc
WHERE NOT EXISTS (SELECT 1 FROM postgresql.stg.nation n WHERE n.nationkey = s.nationkey);

INSERT INTO postgresql.audit.rejects
SELECT rc.run_id, 'STAGING_VALIDATION', 'nation', CAST(n.nationkey AS varchar),
       'regionkey not in region', current_timestamp(6)
FROM postgresql.stg.nation n CROSS JOIN postgresql.stg.run_context rc
WHERE NOT EXISTS (SELECT 1 FROM postgresql.stg.region r WHERE r.regionkey = n.regionkey);
-- 5. Диапазоны и сохранение значимых знаков DOUBLE -> DECIMAL(18,2).
INSERT INTO postgresql.audit.rejects
SELECT rc.run_id, 'STAGING_VALIDATION', 'orders', CAST(o.orderkey AS varchar),
       'numeric range/precision', current_timestamp(6)
FROM postgresql.stg.orders o CROSS JOIN postgresql.stg.run_context rc
WHERE o.totalprice IS NULL
   OR TRY_CAST(o.totalprice AS DECIMAL(18,2)) IS NULL
   OR o.totalprice < 0 OR o.totalprice > 1000000000000000
   OR abs(CAST(CAST(o.totalprice AS DECIMAL(18,2)) AS DOUBLE) - o.totalprice)
      > 1e-9 * greatest(1.0, abs(o.totalprice));

INSERT INTO postgresql.audit.rejects
SELECT rc.run_id, 'STAGING_VALIDATION', 'lineitem',
       concat(CAST(l.orderkey AS varchar), ',', CAST(l.linenumber AS varchar)),
       'numeric range/precision', current_timestamp(6)
FROM postgresql.stg.lineitem l CROSS JOIN postgresql.stg.run_context rc
WHERE l.quantity IS NULL OR l.extendedprice IS NULL OR l.discount IS NULL OR l.tax IS NULL
   OR TRY_CAST(l.quantity AS DECIMAL(18,2)) IS NULL
   OR TRY_CAST(l.extendedprice AS DECIMAL(18,2)) IS NULL
   OR TRY_CAST(l.discount AS DECIMAL(18,2)) IS NULL
   OR TRY_CAST(l.tax AS DECIMAL(18,2)) IS NULL
   OR l.quantity < 1 OR l.quantity > 50
   OR l.discount < 0 OR l.discount > 0.10
   OR l.tax < 0 OR l.tax > 0.08
   OR l.extendedprice < 0 OR l.extendedprice > 1000000000000000
   OR abs(CAST(CAST(l.quantity AS DECIMAL(18,2)) AS DOUBLE) - l.quantity)
      > 1e-9 * greatest(1.0, abs(l.quantity))
   OR abs(CAST(CAST(l.extendedprice AS DECIMAL(18,2)) AS DOUBLE) - l.extendedprice)
      > 1e-9 * greatest(1.0, abs(l.extendedprice))
   OR abs(CAST(CAST(l.discount AS DECIMAL(18,2)) AS DOUBLE) - l.discount)
      > 1e-9 * greatest(1.0, abs(l.discount))
   OR abs(CAST(CAST(l.tax AS DECIMAL(18,2)) AS DOUBLE) - l.tax)
      > 1e-9 * greatest(1.0, abs(l.tax));

INSERT INTO postgresql.audit.rejects
SELECT rc.run_id, 'STAGING_VALIDATION', 'partsupp',
       concat(CAST(ps.partkey AS varchar), ',', CAST(ps.suppkey AS varchar)),
       'numeric range/precision', current_timestamp(6)
FROM postgresql.stg.partsupp ps CROSS JOIN postgresql.stg.run_context rc
WHERE ps.availqty IS NULL OR ps.supplycost IS NULL
   OR ps.availqty < 0 OR ps.availqty > 9999
   OR TRY_CAST(ps.supplycost AS DECIMAL(18,2)) IS NULL
   OR ps.supplycost < 0 OR ps.supplycost > 1000000000000000
   OR abs(CAST(CAST(ps.supplycost AS DECIMAL(18,2)) AS DOUBLE) - ps.supplycost)
      > 1e-9 * greatest(1.0, abs(ps.supplycost));

INSERT INTO postgresql.audit.rejects
SELECT rc.run_id, 'STAGING_VALIDATION', 'part', CAST(p.partkey AS varchar),
       'numeric range/precision', current_timestamp(6)
FROM postgresql.stg.part p CROSS JOIN postgresql.stg.run_context rc
WHERE p.size IS NULL OR p.retailprice IS NULL
   OR p.size < 1 OR p.size > 50
   OR TRY_CAST(p.retailprice AS DECIMAL(18,2)) IS NULL
   OR p.retailprice < 0 OR p.retailprice > 1000000000000000
   OR abs(CAST(CAST(p.retailprice AS DECIMAL(18,2)) AS DOUBLE) - p.retailprice)
      > 1e-9 * greatest(1.0, abs(p.retailprice));

INSERT INTO postgresql.audit.rejects
SELECT rc.run_id, 'STAGING_VALIDATION', 'customer', CAST(c.custkey AS varchar),
       'numeric range/precision', current_timestamp(6)
FROM postgresql.stg.customer c CROSS JOIN postgresql.stg.run_context rc
WHERE c.acctbal IS NULL
   OR TRY_CAST(c.acctbal AS DECIMAL(18,2)) IS NULL
   OR c.acctbal < -999999.99 OR c.acctbal > 9999999.99
   OR abs(CAST(CAST(c.acctbal AS DECIMAL(18,2)) AS DOUBLE) - c.acctbal)
      > 1e-9 * greatest(1.0, abs(c.acctbal));

INSERT INTO postgresql.audit.rejects
SELECT rc.run_id, 'STAGING_VALIDATION', 'supplier', CAST(s.suppkey AS varchar),
       'numeric range/precision', current_timestamp(6)
FROM postgresql.stg.supplier s CROSS JOIN postgresql.stg.run_context rc
WHERE s.acctbal IS NULL
   OR TRY_CAST(s.acctbal AS DECIMAL(18,2)) IS NULL
   OR s.acctbal < -999999.99 OR s.acctbal > 9999999.99
   OR abs(CAST(CAST(s.acctbal AS DECIMAL(18,2)) AS DOUBLE) - s.acctbal)
      > 1e-9 * greatest(1.0, abs(s.acctbal));
-- 6. Конфликт с накопленной DDS: у существующей позиции сменилась пара.
INSERT INTO postgresql.audit.rejects
SELECT rc.run_id, 'STAGING_VALIDATION', 'lineitem',
       concat(CAST(s.orderkey AS varchar), ',', CAST(s.linenumber AS varchar)),
       'conflicting part_supplier pair', current_timestamp(6)
FROM (
  SELECT l.orderkey, l.linenumber,
         lower(to_hex(sha256(to_utf8(concat(
           CAST(length(to_utf8('v1')) AS varchar), ':', 'v1',
           CAST(length(to_utf8('tpch.tiny')) AS varchar), ':', 'tpch.tiny',
           CAST(length(to_utf8('hub_order')) AS varchar), ':', 'hub_order',
           CAST(length(to_utf8(CAST(l.orderkey AS varchar))) AS varchar), ':', CAST(l.orderkey AS varchar)
         ))))) AS order_hk,
         lower(to_hex(sha256(to_utf8(concat(
           CAST(length(to_utf8('v1')) AS varchar), ':', 'v1',
           CAST(length(to_utf8('tpch.tiny')) AS varchar), ':', 'tpch.tiny',
           CAST(length(to_utf8('hub_part')) AS varchar), ':', 'hub_part',
           CAST(length(to_utf8(CAST(l.partkey AS varchar))) AS varchar), ':', CAST(l.partkey AS varchar)
         ))))) AS part_hk,
         lower(to_hex(sha256(to_utf8(concat(
           CAST(length(to_utf8('v1')) AS varchar), ':', 'v1',
           CAST(length(to_utf8('tpch.tiny')) AS varchar), ':', 'tpch.tiny',
           CAST(length(to_utf8('hub_supplier')) AS varchar), ':', 'hub_supplier',
           CAST(length(to_utf8(CAST(l.suppkey AS varchar))) AS varchar), ':', CAST(l.suppkey AS varchar)
         ))))) AS supplier_hk
  FROM postgresql.stg.lineitem l
) s
JOIN postgresql.dds.lnk_lineitem x
  ON x.order_hk = s.order_hk AND x.linenumber = s.linenumber
CROSS JOIN postgresql.stg.run_context rc
WHERE x.part_hk <> s.part_hk OR x.supplier_hk <> s.supplier_hk;

-- 7. Остановка до DDS, если есть хотя бы одна причина отказа.
SELECT CAST(MIN(CASE WHEN cnt = 0 THEN '1' ELSE 'STAGING VALIDATION FAILED' END) AS BIGINT)
FROM (
  SELECT count(*) AS cnt
  FROM postgresql.audit.rejects
  WHERE run_id = (SELECT run_id FROM postgresql.stg.run_context)
) t;

INSERT INTO postgresql.audit.run_events
SELECT rc.run_id, 'STAGING_VALIDATED', 'stg', NULL, NULL,
       (SELECT count(*) FROM postgresql.audit.rejects WHERE run_id = rc.run_id),
       current_timestamp(6), NULL, rc.load_mode, rc.batch_date
FROM postgresql.stg.run_context rc;

-- ==== sql/40_hubs/10_hub_region.sql ====
INSERT INTO postgresql.dds.hub_region (hk, regionkey, load_dts, record_source, run_id)
WITH ctx AS (SELECT load_dts, run_id FROM postgresql.stg.run_context),
src AS (
  SELECT lower(to_hex(sha256(to_utf8(concat(
           CAST(length(to_utf8('v1')) AS varchar), ':', 'v1',
           CAST(length(to_utf8('tpch.tiny')) AS varchar), ':', 'tpch.tiny',
           CAST(length(to_utf8('hub_region')) AS varchar), ':', 'hub_region',
           CAST(length(to_utf8(CAST(r.regionkey AS varchar))) AS varchar), ':', CAST(r.regionkey AS varchar)
         ))))) AS hk,
         r.regionkey, ctx.load_dts, ctx.run_id
  FROM postgresql.stg.region r CROSS JOIN ctx
)
SELECT s.hk, s.regionkey, s.load_dts, 'tpch.tiny.region', s.run_id
FROM src s
WHERE NOT EXISTS (SELECT 1 FROM postgresql.dds.hub_region h WHERE h.hk = s.hk);

-- ==== sql/40_hubs/11_hub_nation.sql ====
INSERT INTO postgresql.dds.hub_nation (hk, nationkey, load_dts, record_source, run_id)
WITH ctx AS (SELECT load_dts, run_id FROM postgresql.stg.run_context),
src AS (
  SELECT lower(to_hex(sha256(to_utf8(concat(
           CAST(length(to_utf8('v1')) AS varchar), ':', 'v1',
           CAST(length(to_utf8('tpch.tiny')) AS varchar), ':', 'tpch.tiny',
           CAST(length(to_utf8('hub_nation')) AS varchar), ':', 'hub_nation',
           CAST(length(to_utf8(CAST(n.nationkey AS varchar))) AS varchar), ':', CAST(n.nationkey AS varchar)
         ))))) AS hk,
         n.nationkey, ctx.load_dts, ctx.run_id
  FROM postgresql.stg.nation n CROSS JOIN ctx
)
SELECT s.hk, s.nationkey, s.load_dts, 'tpch.tiny.nation', s.run_id
FROM src s
WHERE NOT EXISTS (SELECT 1 FROM postgresql.dds.hub_nation h WHERE h.hk = s.hk);

-- ==== sql/40_hubs/12_hub_customer.sql ====
INSERT INTO postgresql.dds.hub_customer (hk, custkey, load_dts, record_source, run_id)
WITH ctx AS (SELECT load_dts, run_id FROM postgresql.stg.run_context),
src AS (
  SELECT lower(to_hex(sha256(to_utf8(concat(
           CAST(length(to_utf8('v1')) AS varchar), ':', 'v1',
           CAST(length(to_utf8('tpch.tiny')) AS varchar), ':', 'tpch.tiny',
           CAST(length(to_utf8('hub_customer')) AS varchar), ':', 'hub_customer',
           CAST(length(to_utf8(CAST(c.custkey AS varchar))) AS varchar), ':', CAST(c.custkey AS varchar)
         ))))) AS hk,
         c.custkey, ctx.load_dts, ctx.run_id
  FROM postgresql.stg.customer c CROSS JOIN ctx
)
SELECT s.hk, s.custkey, s.load_dts, 'tpch.tiny.customer', s.run_id
FROM src s
WHERE NOT EXISTS (SELECT 1 FROM postgresql.dds.hub_customer h WHERE h.hk = s.hk);

-- ==== sql/40_hubs/13_hub_supplier.sql ====
INSERT INTO postgresql.dds.hub_supplier (hk, suppkey, load_dts, record_source, run_id)
WITH ctx AS (SELECT load_dts, run_id FROM postgresql.stg.run_context),
src AS (
  SELECT lower(to_hex(sha256(to_utf8(concat(
           CAST(length(to_utf8('v1')) AS varchar), ':', 'v1',
           CAST(length(to_utf8('tpch.tiny')) AS varchar), ':', 'tpch.tiny',
           CAST(length(to_utf8('hub_supplier')) AS varchar), ':', 'hub_supplier',
           CAST(length(to_utf8(CAST(s.suppkey AS varchar))) AS varchar), ':', CAST(s.suppkey AS varchar)
         ))))) AS hk,
         s.suppkey, ctx.load_dts, ctx.run_id
  FROM postgresql.stg.supplier s CROSS JOIN ctx
)
SELECT s.hk, s.suppkey, s.load_dts, 'tpch.tiny.supplier', s.run_id
FROM src s
WHERE NOT EXISTS (SELECT 1 FROM postgresql.dds.hub_supplier h WHERE h.hk = s.hk);

-- ==== sql/40_hubs/14_hub_part.sql ====
INSERT INTO postgresql.dds.hub_part (hk, partkey, load_dts, record_source, run_id)
WITH ctx AS (SELECT load_dts, run_id FROM postgresql.stg.run_context),
src AS (
  SELECT lower(to_hex(sha256(to_utf8(concat(
           CAST(length(to_utf8('v1')) AS varchar), ':', 'v1',
           CAST(length(to_utf8('tpch.tiny')) AS varchar), ':', 'tpch.tiny',
           CAST(length(to_utf8('hub_part')) AS varchar), ':', 'hub_part',
           CAST(length(to_utf8(CAST(p.partkey AS varchar))) AS varchar), ':', CAST(p.partkey AS varchar)
         ))))) AS hk,
         p.partkey, ctx.load_dts, ctx.run_id
  FROM postgresql.stg.part p CROSS JOIN ctx
)
SELECT s.hk, s.partkey, s.load_dts, 'tpch.tiny.part', s.run_id
FROM src s
WHERE NOT EXISTS (SELECT 1 FROM postgresql.dds.hub_part h WHERE h.hk = s.hk);

-- ==== sql/40_hubs/15_hub_order.sql ====
INSERT INTO postgresql.dds.hub_order (hk, orderkey, load_dts, record_source, run_id)
WITH ctx AS (SELECT load_dts, run_id FROM postgresql.stg.run_context),
src AS (
  SELECT lower(to_hex(sha256(to_utf8(concat(
           CAST(length(to_utf8('v1')) AS varchar), ':', 'v1',
           CAST(length(to_utf8('tpch.tiny')) AS varchar), ':', 'tpch.tiny',
           CAST(length(to_utf8('hub_order')) AS varchar), ':', 'hub_order',
           CAST(length(to_utf8(CAST(o.orderkey AS varchar))) AS varchar), ':', CAST(o.orderkey AS varchar)
         ))))) AS hk,
         o.orderkey, ctx.load_dts, ctx.run_id
  FROM postgresql.stg.orders o CROSS JOIN ctx
)
SELECT s.hk, s.orderkey, s.load_dts, 'tpch.tiny.orders', s.run_id
FROM src s
WHERE NOT EXISTS (SELECT 1 FROM postgresql.dds.hub_order h WHERE h.hk = s.hk);

-- ==== sql/40_hubs/90_audit_hubs.sql ====
INSERT INTO postgresql.audit.run_events
SELECT rc.run_id, 'DDS_HUBS_LOADED', 'dds.hub_region',
       (SELECT count(*) FROM postgresql.stg.region),
       (SELECT count(*) FROM postgresql.dds.hub_region WHERE run_id = rc.run_id), 0,
       current_timestamp(6), NULL, rc.load_mode, rc.batch_date
FROM postgresql.stg.run_context rc;
INSERT INTO postgresql.audit.run_events
SELECT rc.run_id, 'DDS_HUBS_LOADED', 'dds.hub_nation',
       (SELECT count(*) FROM postgresql.stg.nation),
       (SELECT count(*) FROM postgresql.dds.hub_nation WHERE run_id = rc.run_id), 0,
       current_timestamp(6), NULL, rc.load_mode, rc.batch_date
FROM postgresql.stg.run_context rc;
INSERT INTO postgresql.audit.run_events
SELECT rc.run_id, 'DDS_HUBS_LOADED', 'dds.hub_customer',
       (SELECT count(*) FROM postgresql.stg.customer),
       (SELECT count(*) FROM postgresql.dds.hub_customer WHERE run_id = rc.run_id), 0,
       current_timestamp(6), NULL, rc.load_mode, rc.batch_date
FROM postgresql.stg.run_context rc;
INSERT INTO postgresql.audit.run_events
SELECT rc.run_id, 'DDS_HUBS_LOADED', 'dds.hub_supplier',
       (SELECT count(*) FROM postgresql.stg.supplier),
       (SELECT count(*) FROM postgresql.dds.hub_supplier WHERE run_id = rc.run_id), 0,
       current_timestamp(6), NULL, rc.load_mode, rc.batch_date
FROM postgresql.stg.run_context rc;
INSERT INTO postgresql.audit.run_events
SELECT rc.run_id, 'DDS_HUBS_LOADED', 'dds.hub_part',
       (SELECT count(*) FROM postgresql.stg.part),
       (SELECT count(*) FROM postgresql.dds.hub_part WHERE run_id = rc.run_id), 0,
       current_timestamp(6), NULL, rc.load_mode, rc.batch_date
FROM postgresql.stg.run_context rc;
INSERT INTO postgresql.audit.run_events
SELECT rc.run_id, 'DDS_HUBS_LOADED', 'dds.hub_order',
       (SELECT count(*) FROM postgresql.stg.orders),
       (SELECT count(*) FROM postgresql.dds.hub_order WHERE run_id = rc.run_id), 0,
       current_timestamp(6), NULL, rc.load_mode, rc.batch_date
FROM postgresql.stg.run_context rc;

-- ==== sql/50_links/10_lnk_nation_region.sql ====
INSERT INTO postgresql.dds.lnk_nation_region (hk, nation_hk, region_hk, load_dts, record_source, run_id)
WITH ctx AS (SELECT load_dts, run_id FROM postgresql.stg.run_context),
src AS (
  SELECT lower(to_hex(sha256(to_utf8(concat(
           CAST(length(to_utf8('v1')) AS varchar), ':', 'v1',
           CAST(length(to_utf8('tpch.tiny')) AS varchar), ':', 'tpch.tiny',
           CAST(length(to_utf8('lnk_nation_region')) AS varchar), ':', 'lnk_nation_region',
           CAST(length(to_utf8(CAST(n.nationkey AS varchar))) AS varchar), ':', CAST(n.nationkey AS varchar),
           CAST(length(to_utf8(CAST(n.regionkey AS varchar))) AS varchar), ':', CAST(n.regionkey AS varchar)
         ))))) AS hk,
         lower(to_hex(sha256(to_utf8(concat(
           CAST(length(to_utf8('v1')) AS varchar), ':', 'v1',
           CAST(length(to_utf8('tpch.tiny')) AS varchar), ':', 'tpch.tiny',
           CAST(length(to_utf8('hub_nation')) AS varchar), ':', 'hub_nation',
           CAST(length(to_utf8(CAST(n.nationkey AS varchar))) AS varchar), ':', CAST(n.nationkey AS varchar)
         ))))) AS nation_hk,
         lower(to_hex(sha256(to_utf8(concat(
           CAST(length(to_utf8('v1')) AS varchar), ':', 'v1',
           CAST(length(to_utf8('tpch.tiny')) AS varchar), ':', 'tpch.tiny',
           CAST(length(to_utf8('hub_region')) AS varchar), ':', 'hub_region',
           CAST(length(to_utf8(CAST(n.regionkey AS varchar))) AS varchar), ':', CAST(n.regionkey AS varchar)
         ))))) AS region_hk,
         ctx.load_dts, ctx.run_id
  FROM postgresql.stg.nation n CROSS JOIN ctx
)
SELECT s.hk, s.nation_hk, s.region_hk, s.load_dts, 'tpch.tiny.nation', s.run_id
FROM src s
WHERE NOT EXISTS (SELECT 1 FROM postgresql.dds.lnk_nation_region l WHERE l.hk = s.hk);

-- ==== sql/50_links/11_lnk_customer_nation.sql ====
INSERT INTO postgresql.dds.lnk_customer_nation (hk, customer_hk, nation_hk, load_dts, record_source, run_id)
WITH ctx AS (SELECT load_dts, run_id FROM postgresql.stg.run_context),
src AS (
  SELECT lower(to_hex(sha256(to_utf8(concat(
           CAST(length(to_utf8('v1')) AS varchar), ':', 'v1',
           CAST(length(to_utf8('tpch.tiny')) AS varchar), ':', 'tpch.tiny',
           CAST(length(to_utf8('lnk_customer_nation')) AS varchar), ':', 'lnk_customer_nation',
           CAST(length(to_utf8(CAST(c.custkey AS varchar))) AS varchar), ':', CAST(c.custkey AS varchar),
           CAST(length(to_utf8(CAST(c.nationkey AS varchar))) AS varchar), ':', CAST(c.nationkey AS varchar)
         ))))) AS hk,
         lower(to_hex(sha256(to_utf8(concat(
           CAST(length(to_utf8('v1')) AS varchar), ':', 'v1',
           CAST(length(to_utf8('tpch.tiny')) AS varchar), ':', 'tpch.tiny',
           CAST(length(to_utf8('hub_customer')) AS varchar), ':', 'hub_customer',
           CAST(length(to_utf8(CAST(c.custkey AS varchar))) AS varchar), ':', CAST(c.custkey AS varchar)
         ))))) AS customer_hk,
         lower(to_hex(sha256(to_utf8(concat(
           CAST(length(to_utf8('v1')) AS varchar), ':', 'v1',
           CAST(length(to_utf8('tpch.tiny')) AS varchar), ':', 'tpch.tiny',
           CAST(length(to_utf8('hub_nation')) AS varchar), ':', 'hub_nation',
           CAST(length(to_utf8(CAST(c.nationkey AS varchar))) AS varchar), ':', CAST(c.nationkey AS varchar)
         ))))) AS nation_hk,
         ctx.load_dts, ctx.run_id
  FROM postgresql.stg.customer c CROSS JOIN ctx
)
SELECT s.hk, s.customer_hk, s.nation_hk, s.load_dts, 'tpch.tiny.customer', s.run_id
FROM src s
WHERE NOT EXISTS (SELECT 1 FROM postgresql.dds.lnk_customer_nation l WHERE l.hk = s.hk);

-- ==== sql/50_links/12_lnk_supplier_nation.sql ====
INSERT INTO postgresql.dds.lnk_supplier_nation (hk, supplier_hk, nation_hk, load_dts, record_source, run_id)
WITH ctx AS (SELECT load_dts, run_id FROM postgresql.stg.run_context),
src AS (
  SELECT lower(to_hex(sha256(to_utf8(concat(
           CAST(length(to_utf8('v1')) AS varchar), ':', 'v1',
           CAST(length(to_utf8('tpch.tiny')) AS varchar), ':', 'tpch.tiny',
           CAST(length(to_utf8('lnk_supplier_nation')) AS varchar), ':', 'lnk_supplier_nation',
           CAST(length(to_utf8(CAST(s.suppkey AS varchar))) AS varchar), ':', CAST(s.suppkey AS varchar),
           CAST(length(to_utf8(CAST(s.nationkey AS varchar))) AS varchar), ':', CAST(s.nationkey AS varchar)
         ))))) AS hk,
         lower(to_hex(sha256(to_utf8(concat(
           CAST(length(to_utf8('v1')) AS varchar), ':', 'v1',
           CAST(length(to_utf8('tpch.tiny')) AS varchar), ':', 'tpch.tiny',
           CAST(length(to_utf8('hub_supplier')) AS varchar), ':', 'hub_supplier',
           CAST(length(to_utf8(CAST(s.suppkey AS varchar))) AS varchar), ':', CAST(s.suppkey AS varchar)
         ))))) AS supplier_hk,
         lower(to_hex(sha256(to_utf8(concat(
           CAST(length(to_utf8('v1')) AS varchar), ':', 'v1',
           CAST(length(to_utf8('tpch.tiny')) AS varchar), ':', 'tpch.tiny',
           CAST(length(to_utf8('hub_nation')) AS varchar), ':', 'hub_nation',
           CAST(length(to_utf8(CAST(s.nationkey AS varchar))) AS varchar), ':', CAST(s.nationkey AS varchar)
         ))))) AS nation_hk,
         ctx.load_dts, ctx.run_id
  FROM postgresql.stg.supplier s CROSS JOIN ctx
)
SELECT s.hk, s.supplier_hk, s.nation_hk, s.load_dts, 'tpch.tiny.supplier', s.run_id
FROM src s
WHERE NOT EXISTS (SELECT 1 FROM postgresql.dds.lnk_supplier_nation l WHERE l.hk = s.hk);

-- ==== sql/50_links/13_lnk_order_customer.sql ====
INSERT INTO postgresql.dds.lnk_order_customer (hk, order_hk, customer_hk, load_dts, record_source, run_id)
WITH ctx AS (SELECT load_dts, run_id FROM postgresql.stg.run_context),
src AS (
  SELECT lower(to_hex(sha256(to_utf8(concat(
           CAST(length(to_utf8('v1')) AS varchar), ':', 'v1',
           CAST(length(to_utf8('tpch.tiny')) AS varchar), ':', 'tpch.tiny',
           CAST(length(to_utf8('lnk_order_customer')) AS varchar), ':', 'lnk_order_customer',
           CAST(length(to_utf8(CAST(o.orderkey AS varchar))) AS varchar), ':', CAST(o.orderkey AS varchar),
           CAST(length(to_utf8(CAST(o.custkey AS varchar))) AS varchar), ':', CAST(o.custkey AS varchar)
         ))))) AS hk,
         lower(to_hex(sha256(to_utf8(concat(
           CAST(length(to_utf8('v1')) AS varchar), ':', 'v1',
           CAST(length(to_utf8('tpch.tiny')) AS varchar), ':', 'tpch.tiny',
           CAST(length(to_utf8('hub_order')) AS varchar), ':', 'hub_order',
           CAST(length(to_utf8(CAST(o.orderkey AS varchar))) AS varchar), ':', CAST(o.orderkey AS varchar)
         ))))) AS order_hk,
         lower(to_hex(sha256(to_utf8(concat(
           CAST(length(to_utf8('v1')) AS varchar), ':', 'v1',
           CAST(length(to_utf8('tpch.tiny')) AS varchar), ':', 'tpch.tiny',
           CAST(length(to_utf8('hub_customer')) AS varchar), ':', 'hub_customer',
           CAST(length(to_utf8(CAST(o.custkey AS varchar))) AS varchar), ':', CAST(o.custkey AS varchar)
         ))))) AS customer_hk,
         ctx.load_dts, ctx.run_id
  FROM postgresql.stg.orders o CROSS JOIN ctx
)
SELECT s.hk, s.order_hk, s.customer_hk, s.load_dts, 'tpch.tiny.orders', s.run_id
FROM src s
WHERE NOT EXISTS (SELECT 1 FROM postgresql.dds.lnk_order_customer l WHERE l.hk = s.hk);

-- ==== sql/50_links/14_lnk_part_supplier.sql ====
INSERT INTO postgresql.dds.lnk_part_supplier (hk, part_hk, supplier_hk, load_dts, record_source, run_id)
WITH ctx AS (SELECT load_dts, run_id FROM postgresql.stg.run_context),
src AS (
  SELECT lower(to_hex(sha256(to_utf8(concat(
           CAST(length(to_utf8('v1')) AS varchar), ':', 'v1',
           CAST(length(to_utf8('tpch.tiny')) AS varchar), ':', 'tpch.tiny',
           CAST(length(to_utf8('lnk_part_supplier')) AS varchar), ':', 'lnk_part_supplier',
           CAST(length(to_utf8(CAST(ps.partkey AS varchar))) AS varchar), ':', CAST(ps.partkey AS varchar),
           CAST(length(to_utf8(CAST(ps.suppkey AS varchar))) AS varchar), ':', CAST(ps.suppkey AS varchar)
         ))))) AS hk,
         lower(to_hex(sha256(to_utf8(concat(
           CAST(length(to_utf8('v1')) AS varchar), ':', 'v1',
           CAST(length(to_utf8('tpch.tiny')) AS varchar), ':', 'tpch.tiny',
           CAST(length(to_utf8('hub_part')) AS varchar), ':', 'hub_part',
           CAST(length(to_utf8(CAST(ps.partkey AS varchar))) AS varchar), ':', CAST(ps.partkey AS varchar)
         ))))) AS part_hk,
         lower(to_hex(sha256(to_utf8(concat(
           CAST(length(to_utf8('v1')) AS varchar), ':', 'v1',
           CAST(length(to_utf8('tpch.tiny')) AS varchar), ':', 'tpch.tiny',
           CAST(length(to_utf8('hub_supplier')) AS varchar), ':', 'hub_supplier',
           CAST(length(to_utf8(CAST(ps.suppkey AS varchar))) AS varchar), ':', CAST(ps.suppkey AS varchar)
         ))))) AS supplier_hk,
         ctx.load_dts, ctx.run_id
  FROM postgresql.stg.partsupp ps CROSS JOIN ctx
)
SELECT s.hk, s.part_hk, s.supplier_hk, s.load_dts, 'tpch.tiny.partsupp', s.run_id
FROM src s
WHERE NOT EXISTS (SELECT 1 FROM postgresql.dds.lnk_part_supplier l WHERE l.hk = s.hk);

-- ==== sql/50_links/15_lnk_lineitem.sql ====
INSERT INTO postgresql.dds.lnk_lineitem (hk, order_hk, part_hk, supplier_hk, linenumber, load_dts, record_source, run_id)
WITH ctx AS (SELECT load_dts, run_id FROM postgresql.stg.run_context),
src AS (
  SELECT lower(to_hex(sha256(to_utf8(concat(
           CAST(length(to_utf8('v1')) AS varchar), ':', 'v1',
           CAST(length(to_utf8('tpch.tiny')) AS varchar), ':', 'tpch.tiny',
           CAST(length(to_utf8('lnk_lineitem')) AS varchar), ':', 'lnk_lineitem',
           CAST(length(to_utf8(CAST(l.orderkey AS varchar))) AS varchar), ':', CAST(l.orderkey AS varchar),
           CAST(length(to_utf8(CAST(l.partkey AS varchar))) AS varchar), ':', CAST(l.partkey AS varchar),
           CAST(length(to_utf8(CAST(l.suppkey AS varchar))) AS varchar), ':', CAST(l.suppkey AS varchar),
           CAST(length(to_utf8(CAST(l.linenumber AS varchar))) AS varchar), ':', CAST(l.linenumber AS varchar)
         ))))) AS hk,
         lower(to_hex(sha256(to_utf8(concat(
           CAST(length(to_utf8('v1')) AS varchar), ':', 'v1',
           CAST(length(to_utf8('tpch.tiny')) AS varchar), ':', 'tpch.tiny',
           CAST(length(to_utf8('hub_order')) AS varchar), ':', 'hub_order',
           CAST(length(to_utf8(CAST(l.orderkey AS varchar))) AS varchar), ':', CAST(l.orderkey AS varchar)
         ))))) AS order_hk,
         lower(to_hex(sha256(to_utf8(concat(
           CAST(length(to_utf8('v1')) AS varchar), ':', 'v1',
           CAST(length(to_utf8('tpch.tiny')) AS varchar), ':', 'tpch.tiny',
           CAST(length(to_utf8('hub_part')) AS varchar), ':', 'hub_part',
           CAST(length(to_utf8(CAST(l.partkey AS varchar))) AS varchar), ':', CAST(l.partkey AS varchar)
         ))))) AS part_hk,
         lower(to_hex(sha256(to_utf8(concat(
           CAST(length(to_utf8('v1')) AS varchar), ':', 'v1',
           CAST(length(to_utf8('tpch.tiny')) AS varchar), ':', 'tpch.tiny',
           CAST(length(to_utf8('hub_supplier')) AS varchar), ':', 'hub_supplier',
           CAST(length(to_utf8(CAST(l.suppkey AS varchar))) AS varchar), ':', CAST(l.suppkey AS varchar)
         ))))) AS supplier_hk,
         l.linenumber, ctx.load_dts, ctx.run_id
  FROM postgresql.stg.lineitem l CROSS JOIN ctx
)
SELECT s.hk, s.order_hk, s.part_hk, s.supplier_hk, s.linenumber, s.load_dts, 'tpch.tiny.lineitem', s.run_id
FROM src s
WHERE NOT EXISTS (SELECT 1 FROM postgresql.dds.lnk_lineitem l WHERE l.hk = s.hk);

-- ==== sql/50_links/90_audit_links.sql ====
INSERT INTO postgresql.audit.run_events
SELECT rc.run_id, 'DDS_LINKS_LOADED', 'dds.lnk_nation_region',
       (SELECT count(*) FROM postgresql.stg.nation),
       (SELECT count(*) FROM postgresql.dds.lnk_nation_region WHERE run_id = rc.run_id), 0,
       current_timestamp(6), NULL, rc.load_mode, rc.batch_date
FROM postgresql.stg.run_context rc;
INSERT INTO postgresql.audit.run_events
SELECT rc.run_id, 'DDS_LINKS_LOADED', 'dds.lnk_customer_nation',
       (SELECT count(*) FROM postgresql.stg.customer),
       (SELECT count(*) FROM postgresql.dds.lnk_customer_nation WHERE run_id = rc.run_id), 0,
       current_timestamp(6), NULL, rc.load_mode, rc.batch_date
FROM postgresql.stg.run_context rc;
INSERT INTO postgresql.audit.run_events
SELECT rc.run_id, 'DDS_LINKS_LOADED', 'dds.lnk_supplier_nation',
       (SELECT count(*) FROM postgresql.stg.supplier),
       (SELECT count(*) FROM postgresql.dds.lnk_supplier_nation WHERE run_id = rc.run_id), 0,
       current_timestamp(6), NULL, rc.load_mode, rc.batch_date
FROM postgresql.stg.run_context rc;
INSERT INTO postgresql.audit.run_events
SELECT rc.run_id, 'DDS_LINKS_LOADED', 'dds.lnk_order_customer',
       (SELECT count(*) FROM postgresql.stg.orders),
       (SELECT count(*) FROM postgresql.dds.lnk_order_customer WHERE run_id = rc.run_id), 0,
       current_timestamp(6), NULL, rc.load_mode, rc.batch_date
FROM postgresql.stg.run_context rc;
INSERT INTO postgresql.audit.run_events
SELECT rc.run_id, 'DDS_LINKS_LOADED', 'dds.lnk_part_supplier',
       (SELECT count(*) FROM postgresql.stg.partsupp),
       (SELECT count(*) FROM postgresql.dds.lnk_part_supplier WHERE run_id = rc.run_id), 0,
       current_timestamp(6), NULL, rc.load_mode, rc.batch_date
FROM postgresql.stg.run_context rc;
INSERT INTO postgresql.audit.run_events
SELECT rc.run_id, 'DDS_LINKS_LOADED', 'dds.lnk_lineitem',
       (SELECT count(*) FROM postgresql.stg.lineitem),
       (SELECT count(*) FROM postgresql.dds.lnk_lineitem WHERE run_id = rc.run_id), 0,
       current_timestamp(6), NULL, rc.load_mode, rc.batch_date
FROM postgresql.stg.run_context rc;

-- ==== sql/60_sats/10_sat_region.sql ====
INSERT INTO postgresql.dds.sat_region (parent_hk, hashdiff, name, comment, load_dts, record_source, run_id)
WITH ctx AS (SELECT load_dts, run_id FROM postgresql.stg.run_context),
src AS (
  SELECT lower(to_hex(sha256(to_utf8(concat(
           CAST(length(to_utf8('v1')) AS varchar), ':', 'v1',
           CAST(length(to_utf8('tpch.tiny')) AS varchar), ':', 'tpch.tiny',
           CAST(length(to_utf8('hub_region')) AS varchar), ':', 'hub_region',
           CAST(length(to_utf8(CAST(r.regionkey AS varchar))) AS varchar), ':', CAST(r.regionkey AS varchar)
         ))))) AS parent_hk,
         r.name, r.comment, ctx.load_dts, ctx.run_id
  FROM postgresql.stg.region r CROSS JOIN ctx
),
hashed AS (
  SELECT parent_hk,
         lower(to_hex(sha256(to_utf8(concat(
           CAST(length(to_utf8('v1')) AS varchar), ':', 'v1',
           CAST(length(to_utf8('sat_region')) AS varchar), ':', 'sat_region',
           CASE WHEN name IS NULL THEN 'N;' ELSE concat(CAST(length(to_utf8(name)) AS varchar), ':', name) END,
           CASE WHEN comment IS NULL THEN 'N;' ELSE concat(CAST(length(to_utf8(comment)) AS varchar), ':', comment) END
         ))))) AS hashdiff,
         name, comment, load_dts, run_id
  FROM src
),
last AS (
  SELECT parent_hk, hashdiff FROM (
    SELECT parent_hk, hashdiff, row_number() OVER (PARTITION BY parent_hk ORDER BY load_dts DESC) AS rn
    FROM postgresql.dds.sat_region
  ) WHERE rn = 1
)
SELECT h.parent_hk, h.hashdiff, h.name, h.comment, h.load_dts, 'tpch.tiny.region', h.run_id
FROM hashed h LEFT JOIN last l ON l.parent_hk = h.parent_hk
WHERE l.hashdiff IS NULL OR l.hashdiff <> h.hashdiff;

-- ==== sql/60_sats/11_sat_nation.sql ====
INSERT INTO postgresql.dds.sat_nation (parent_hk, hashdiff, name, comment, load_dts, record_source, run_id)
WITH ctx AS (SELECT load_dts, run_id FROM postgresql.stg.run_context),
src AS (
  SELECT lower(to_hex(sha256(to_utf8(concat(
           CAST(length(to_utf8('v1')) AS varchar), ':', 'v1',
           CAST(length(to_utf8('tpch.tiny')) AS varchar), ':', 'tpch.tiny',
           CAST(length(to_utf8('hub_nation')) AS varchar), ':', 'hub_nation',
           CAST(length(to_utf8(CAST(n.nationkey AS varchar))) AS varchar), ':', CAST(n.nationkey AS varchar)
         ))))) AS parent_hk,
         n.name, n.comment, ctx.load_dts, ctx.run_id
  FROM postgresql.stg.nation n CROSS JOIN ctx
),
hashed AS (
  SELECT parent_hk,
         lower(to_hex(sha256(to_utf8(concat(
           CAST(length(to_utf8('v1')) AS varchar), ':', 'v1',
           CAST(length(to_utf8('sat_nation')) AS varchar), ':', 'sat_nation',
           CASE WHEN name IS NULL THEN 'N;' ELSE concat(CAST(length(to_utf8(name)) AS varchar), ':', name) END,
           CASE WHEN comment IS NULL THEN 'N;' ELSE concat(CAST(length(to_utf8(comment)) AS varchar), ':', comment) END
         ))))) AS hashdiff,
         name, comment, load_dts, run_id
  FROM src
),
last AS (
  SELECT parent_hk, hashdiff FROM (
    SELECT parent_hk, hashdiff, row_number() OVER (PARTITION BY parent_hk ORDER BY load_dts DESC) AS rn
    FROM postgresql.dds.sat_nation
  ) WHERE rn = 1
)
SELECT h.parent_hk, h.hashdiff, h.name, h.comment, h.load_dts, 'tpch.tiny.nation', h.run_id
FROM hashed h LEFT JOIN last l ON l.parent_hk = h.parent_hk
WHERE l.hashdiff IS NULL OR l.hashdiff <> h.hashdiff;

-- ==== sql/60_sats/12_sat_customer.sql ====
INSERT INTO postgresql.dds.sat_customer
  (parent_hk, hashdiff, name, address, phone, acctbal, mktsegment, comment, load_dts, record_source, run_id)
WITH ctx AS (SELECT load_dts, run_id FROM postgresql.stg.run_context),
src AS (
  SELECT lower(to_hex(sha256(to_utf8(concat(
           CAST(length(to_utf8('v1')) AS varchar), ':', 'v1',
           CAST(length(to_utf8('tpch.tiny')) AS varchar), ':', 'tpch.tiny',
           CAST(length(to_utf8('hub_customer')) AS varchar), ':', 'hub_customer',
           CAST(length(to_utf8(CAST(c.custkey AS varchar))) AS varchar), ':', CAST(c.custkey AS varchar)
         ))))) AS parent_hk,
         c.name, c.address, c.phone, CAST(c.acctbal AS DECIMAL(18,2)) AS acctbal,
         c.mktsegment, c.comment, ctx.load_dts, ctx.run_id
  FROM postgresql.stg.customer c CROSS JOIN ctx
),
hashed AS (
  SELECT parent_hk,
         lower(to_hex(sha256(to_utf8(concat(
           CAST(length(to_utf8('v1')) AS varchar), ':', 'v1',
           CAST(length(to_utf8('sat_customer')) AS varchar), ':', 'sat_customer',
           CASE WHEN name IS NULL THEN 'N;' ELSE concat(CAST(length(to_utf8(name)) AS varchar), ':', name) END,
           CASE WHEN address IS NULL THEN 'N;' ELSE concat(CAST(length(to_utf8(address)) AS varchar), ':', address) END,
           CASE WHEN phone IS NULL THEN 'N;' ELSE concat(CAST(length(to_utf8(phone)) AS varchar), ':', phone) END,
           CAST(length(to_utf8(CAST(acctbal AS varchar))) AS varchar), ':', CAST(acctbal AS varchar),
           CASE WHEN mktsegment IS NULL THEN 'N;' ELSE concat(CAST(length(to_utf8(mktsegment)) AS varchar), ':', mktsegment) END,
           CASE WHEN comment IS NULL THEN 'N;' ELSE concat(CAST(length(to_utf8(comment)) AS varchar), ':', comment) END
         ))))) AS hashdiff,
         name, address, phone, acctbal, mktsegment, comment, load_dts, run_id
  FROM src
),
last AS (
  SELECT parent_hk, hashdiff FROM (
    SELECT parent_hk, hashdiff, row_number() OVER (PARTITION BY parent_hk ORDER BY load_dts DESC) AS rn
    FROM postgresql.dds.sat_customer
  ) WHERE rn = 1
)
SELECT h.parent_hk, h.hashdiff, h.name, h.address, h.phone, h.acctbal, h.mktsegment, h.comment,
       h.load_dts, 'tpch.tiny.customer', h.run_id
FROM hashed h LEFT JOIN last l ON l.parent_hk = h.parent_hk
WHERE l.hashdiff IS NULL OR l.hashdiff <> h.hashdiff;

-- ==== sql/60_sats/13_sat_supplier.sql ====
INSERT INTO postgresql.dds.sat_supplier
  (parent_hk, hashdiff, name, address, phone, acctbal, comment, load_dts, record_source, run_id)
WITH ctx AS (SELECT load_dts, run_id FROM postgresql.stg.run_context),
src AS (
  SELECT lower(to_hex(sha256(to_utf8(concat(
           CAST(length(to_utf8('v1')) AS varchar), ':', 'v1',
           CAST(length(to_utf8('tpch.tiny')) AS varchar), ':', 'tpch.tiny',
           CAST(length(to_utf8('hub_supplier')) AS varchar), ':', 'hub_supplier',
           CAST(length(to_utf8(CAST(s.suppkey AS varchar))) AS varchar), ':', CAST(s.suppkey AS varchar)
         ))))) AS parent_hk,
         s.name, s.address, s.phone, CAST(s.acctbal AS DECIMAL(18,2)) AS acctbal,
         s.comment, ctx.load_dts, ctx.run_id
  FROM postgresql.stg.supplier s CROSS JOIN ctx
),
hashed AS (
  SELECT parent_hk,
         lower(to_hex(sha256(to_utf8(concat(
           CAST(length(to_utf8('v1')) AS varchar), ':', 'v1',
           CAST(length(to_utf8('sat_supplier')) AS varchar), ':', 'sat_supplier',
           CASE WHEN name IS NULL THEN 'N;' ELSE concat(CAST(length(to_utf8(name)) AS varchar), ':', name) END,
           CASE WHEN address IS NULL THEN 'N;' ELSE concat(CAST(length(to_utf8(address)) AS varchar), ':', address) END,
           CASE WHEN phone IS NULL THEN 'N;' ELSE concat(CAST(length(to_utf8(phone)) AS varchar), ':', phone) END,
           CAST(length(to_utf8(CAST(acctbal AS varchar))) AS varchar), ':', CAST(acctbal AS varchar),
           CASE WHEN comment IS NULL THEN 'N;' ELSE concat(CAST(length(to_utf8(comment)) AS varchar), ':', comment) END
         ))))) AS hashdiff,
         name, address, phone, acctbal, comment, load_dts, run_id
  FROM src
),
last AS (
  SELECT parent_hk, hashdiff FROM (
    SELECT parent_hk, hashdiff, row_number() OVER (PARTITION BY parent_hk ORDER BY load_dts DESC) AS rn
    FROM postgresql.dds.sat_supplier
  ) WHERE rn = 1
)
SELECT h.parent_hk, h.hashdiff, h.name, h.address, h.phone, h.acctbal, h.comment,
       h.load_dts, 'tpch.tiny.supplier', h.run_id
FROM hashed h LEFT JOIN last l ON l.parent_hk = h.parent_hk
WHERE l.hashdiff IS NULL OR l.hashdiff <> h.hashdiff;

-- ==== sql/60_sats/14_sat_part.sql ====
INSERT INTO postgresql.dds.sat_part
  (parent_hk, hashdiff, name, mfgr, brand, type, size, container, retailprice, comment, load_dts, record_source, run_id)
WITH ctx AS (SELECT load_dts, run_id FROM postgresql.stg.run_context),
src AS (
  SELECT lower(to_hex(sha256(to_utf8(concat(
           CAST(length(to_utf8('v1')) AS varchar), ':', 'v1',
           CAST(length(to_utf8('tpch.tiny')) AS varchar), ':', 'tpch.tiny',
           CAST(length(to_utf8('hub_part')) AS varchar), ':', 'hub_part',
           CAST(length(to_utf8(CAST(p.partkey AS varchar))) AS varchar), ':', CAST(p.partkey AS varchar)
         ))))) AS parent_hk,
         p.name, p.mfgr, p.brand, p.type, p.size, p.container,
         CAST(p.retailprice AS DECIMAL(18,2)) AS retailprice, p.comment, ctx.load_dts, ctx.run_id
  FROM postgresql.stg.part p CROSS JOIN ctx
),
hashed AS (
  SELECT parent_hk,
         lower(to_hex(sha256(to_utf8(concat(
           CAST(length(to_utf8('v1')) AS varchar), ':', 'v1',
           CAST(length(to_utf8('sat_part')) AS varchar), ':', 'sat_part',
           CASE WHEN name IS NULL THEN 'N;' ELSE concat(CAST(length(to_utf8(name)) AS varchar), ':', name) END,
           CASE WHEN mfgr IS NULL THEN 'N;' ELSE concat(CAST(length(to_utf8(mfgr)) AS varchar), ':', mfgr) END,
           CASE WHEN brand IS NULL THEN 'N;' ELSE concat(CAST(length(to_utf8(brand)) AS varchar), ':', brand) END,
           CASE WHEN type IS NULL THEN 'N;' ELSE concat(CAST(length(to_utf8(type)) AS varchar), ':', type) END,
           CAST(length(to_utf8(CAST(size AS varchar))) AS varchar), ':', CAST(size AS varchar),
           CASE WHEN container IS NULL THEN 'N;' ELSE concat(CAST(length(to_utf8(container)) AS varchar), ':', container) END,
           CAST(length(to_utf8(CAST(retailprice AS varchar))) AS varchar), ':', CAST(retailprice AS varchar),
           CASE WHEN comment IS NULL THEN 'N;' ELSE concat(CAST(length(to_utf8(comment)) AS varchar), ':', comment) END
         ))))) AS hashdiff,
         name, mfgr, brand, type, size, container, retailprice, comment, load_dts, run_id
  FROM src
),
last AS (
  SELECT parent_hk, hashdiff FROM (
    SELECT parent_hk, hashdiff, row_number() OVER (PARTITION BY parent_hk ORDER BY load_dts DESC) AS rn
    FROM postgresql.dds.sat_part
  ) WHERE rn = 1
)
SELECT h.parent_hk, h.hashdiff, h.name, h.mfgr, h.brand, h.type, h.size, h.container, h.retailprice, h.comment,
       h.load_dts, 'tpch.tiny.part', h.run_id
FROM hashed h LEFT JOIN last l ON l.parent_hk = h.parent_hk
WHERE l.hashdiff IS NULL OR l.hashdiff <> h.hashdiff;

-- ==== sql/60_sats/15_sat_partsupp.sql ====
INSERT INTO postgresql.dds.sat_partsupp (parent_hk, hashdiff, availqty, supplycost, comment, load_dts, record_source, run_id)
WITH ctx AS (SELECT load_dts, run_id FROM postgresql.stg.run_context),
src AS (
  SELECT lower(to_hex(sha256(to_utf8(concat(
           CAST(length(to_utf8('v1')) AS varchar), ':', 'v1',
           CAST(length(to_utf8('tpch.tiny')) AS varchar), ':', 'tpch.tiny',
           CAST(length(to_utf8('lnk_part_supplier')) AS varchar), ':', 'lnk_part_supplier',
           CAST(length(to_utf8(CAST(ps.partkey AS varchar))) AS varchar), ':', CAST(ps.partkey AS varchar),
           CAST(length(to_utf8(CAST(ps.suppkey AS varchar))) AS varchar), ':', CAST(ps.suppkey AS varchar)
         ))))) AS parent_hk,
         ps.availqty, CAST(ps.supplycost AS DECIMAL(18,2)) AS supplycost,
         ps.comment, ctx.load_dts, ctx.run_id
  FROM postgresql.stg.partsupp ps CROSS JOIN ctx
),
hashed AS (
  SELECT parent_hk,
         lower(to_hex(sha256(to_utf8(concat(
           CAST(length(to_utf8('v1')) AS varchar), ':', 'v1',
           CAST(length(to_utf8('sat_partsupp')) AS varchar), ':', 'sat_partsupp',
           CAST(length(to_utf8(CAST(availqty AS varchar))) AS varchar), ':', CAST(availqty AS varchar),
           CAST(length(to_utf8(CAST(supplycost AS varchar))) AS varchar), ':', CAST(supplycost AS varchar),
           CASE WHEN comment IS NULL THEN 'N;' ELSE concat(CAST(length(to_utf8(comment)) AS varchar), ':', comment) END
         ))))) AS hashdiff,
         availqty, supplycost, comment, load_dts, run_id
  FROM src
),
last AS (
  SELECT parent_hk, hashdiff FROM (
    SELECT parent_hk, hashdiff, row_number() OVER (PARTITION BY parent_hk ORDER BY load_dts DESC) AS rn
    FROM postgresql.dds.sat_partsupp
  ) WHERE rn = 1
)
SELECT h.parent_hk, h.hashdiff, h.availqty, h.supplycost, h.comment, h.load_dts, 'tpch.tiny.partsupp', h.run_id
FROM hashed h LEFT JOIN last l ON l.parent_hk = h.parent_hk
WHERE l.hashdiff IS NULL OR l.hashdiff <> h.hashdiff;

-- ==== sql/60_sats/16_sat_order.sql ====
INSERT INTO postgresql.dds.sat_order
  (parent_hk, hashdiff, orderstatus, totalprice, orderdate, orderpriority, clerk, shippriority, comment, load_dts, record_source, run_id)
WITH ctx AS (SELECT load_dts, run_id FROM postgresql.stg.run_context),
src AS (
  SELECT lower(to_hex(sha256(to_utf8(concat(
           CAST(length(to_utf8('v1')) AS varchar), ':', 'v1',
           CAST(length(to_utf8('tpch.tiny')) AS varchar), ':', 'tpch.tiny',
           CAST(length(to_utf8('hub_order')) AS varchar), ':', 'hub_order',
           CAST(length(to_utf8(CAST(o.orderkey AS varchar))) AS varchar), ':', CAST(o.orderkey AS varchar)
         ))))) AS parent_hk,
         o.orderstatus, CAST(o.totalprice AS DECIMAL(18,2)) AS totalprice, o.orderdate,
         o.orderpriority, o.clerk, o.shippriority, o.comment, ctx.load_dts, ctx.run_id
  FROM postgresql.stg.orders o CROSS JOIN ctx
),
hashed AS (
  SELECT parent_hk,
         lower(to_hex(sha256(to_utf8(concat(
           CAST(length(to_utf8('v1')) AS varchar), ':', 'v1',
           CAST(length(to_utf8('sat_order')) AS varchar), ':', 'sat_order',
           CASE WHEN orderstatus IS NULL THEN 'N;' ELSE concat(CAST(length(to_utf8(orderstatus)) AS varchar), ':', orderstatus) END,
           CAST(length(to_utf8(CAST(totalprice AS varchar))) AS varchar), ':', CAST(totalprice AS varchar),
           CAST(length(to_utf8(CAST(orderdate AS varchar))) AS varchar), ':', CAST(orderdate AS varchar),
           CASE WHEN orderpriority IS NULL THEN 'N;' ELSE concat(CAST(length(to_utf8(orderpriority)) AS varchar), ':', orderpriority) END,
           CASE WHEN clerk IS NULL THEN 'N;' ELSE concat(CAST(length(to_utf8(clerk)) AS varchar), ':', clerk) END,
           CAST(length(to_utf8(CAST(shippriority AS varchar))) AS varchar), ':', CAST(shippriority AS varchar),
           CASE WHEN comment IS NULL THEN 'N;' ELSE concat(CAST(length(to_utf8(comment)) AS varchar), ':', comment) END
         ))))) AS hashdiff,
         orderstatus, totalprice, orderdate, orderpriority, clerk, shippriority, comment, load_dts, run_id
  FROM src
),
last AS (
  SELECT parent_hk, hashdiff FROM (
    SELECT parent_hk, hashdiff, row_number() OVER (PARTITION BY parent_hk ORDER BY load_dts DESC) AS rn
    FROM postgresql.dds.sat_order
  ) WHERE rn = 1
)
SELECT h.parent_hk, h.hashdiff, h.orderstatus, h.totalprice, h.orderdate, h.orderpriority, h.clerk,
       h.shippriority, h.comment, h.load_dts, 'tpch.tiny.orders', h.run_id
FROM hashed h LEFT JOIN last l ON l.parent_hk = h.parent_hk
WHERE l.hashdiff IS NULL OR l.hashdiff <> h.hashdiff;

-- ==== sql/60_sats/17_sat_lineitem.sql ====
INSERT INTO postgresql.dds.sat_lineitem
  (parent_hk, hashdiff, quantity, extendedprice, discount, tax, returnflag, linestatus,
   shipdate, commitdate, receiptdate, shipinstruct, shipmode, comment, load_dts, record_source, run_id)
WITH ctx AS (SELECT load_dts, run_id FROM postgresql.stg.run_context),
src AS (
  SELECT lower(to_hex(sha256(to_utf8(concat(
           CAST(length(to_utf8('v1')) AS varchar), ':', 'v1',
           CAST(length(to_utf8('tpch.tiny')) AS varchar), ':', 'tpch.tiny',
           CAST(length(to_utf8('lnk_lineitem')) AS varchar), ':', 'lnk_lineitem',
           CAST(length(to_utf8(CAST(l.orderkey AS varchar))) AS varchar), ':', CAST(l.orderkey AS varchar),
           CAST(length(to_utf8(CAST(l.partkey AS varchar))) AS varchar), ':', CAST(l.partkey AS varchar),
           CAST(length(to_utf8(CAST(l.suppkey AS varchar))) AS varchar), ':', CAST(l.suppkey AS varchar),
           CAST(length(to_utf8(CAST(l.linenumber AS varchar))) AS varchar), ':', CAST(l.linenumber AS varchar)
         ))))) AS parent_hk,
         CAST(l.quantity AS DECIMAL(18,2)) AS quantity,
         CAST(l.extendedprice AS DECIMAL(18,2)) AS extendedprice,
         CAST(l.discount AS DECIMAL(18,2)) AS discount,
         CAST(l.tax AS DECIMAL(18,2)) AS tax,
         l.returnflag, l.linestatus, l.shipdate, l.commitdate, l.receiptdate,
         l.shipinstruct, l.shipmode, l.comment, ctx.load_dts, ctx.run_id
  FROM postgresql.stg.lineitem l CROSS JOIN ctx
),
hashed AS (
  SELECT parent_hk,
         lower(to_hex(sha256(to_utf8(concat(
           CAST(length(to_utf8('v1')) AS varchar), ':', 'v1',
           CAST(length(to_utf8('sat_lineitem')) AS varchar), ':', 'sat_lineitem',
           CAST(length(to_utf8(CAST(quantity AS varchar))) AS varchar), ':', CAST(quantity AS varchar),
           CAST(length(to_utf8(CAST(extendedprice AS varchar))) AS varchar), ':', CAST(extendedprice AS varchar),
           CAST(length(to_utf8(CAST(discount AS varchar))) AS varchar), ':', CAST(discount AS varchar),
           CAST(length(to_utf8(CAST(tax AS varchar))) AS varchar), ':', CAST(tax AS varchar),
           CASE WHEN returnflag IS NULL THEN 'N;' ELSE concat(CAST(length(to_utf8(returnflag)) AS varchar), ':', returnflag) END,
           CASE WHEN linestatus IS NULL THEN 'N;' ELSE concat(CAST(length(to_utf8(linestatus)) AS varchar), ':', linestatus) END,
           CAST(length(to_utf8(CAST(shipdate AS varchar))) AS varchar), ':', CAST(shipdate AS varchar),
           CAST(length(to_utf8(CAST(commitdate AS varchar))) AS varchar), ':', CAST(commitdate AS varchar),
           CAST(length(to_utf8(CAST(receiptdate AS varchar))) AS varchar), ':', CAST(receiptdate AS varchar),
           CASE WHEN shipinstruct IS NULL THEN 'N;' ELSE concat(CAST(length(to_utf8(shipinstruct)) AS varchar), ':', shipinstruct) END,
           CASE WHEN shipmode IS NULL THEN 'N;' ELSE concat(CAST(length(to_utf8(shipmode)) AS varchar), ':', shipmode) END,
           CASE WHEN comment IS NULL THEN 'N;' ELSE concat(CAST(length(to_utf8(comment)) AS varchar), ':', comment) END
         ))))) AS hashdiff,
         quantity, extendedprice, discount, tax, returnflag, linestatus, shipdate, commitdate,
         receiptdate, shipinstruct, shipmode, comment, load_dts, run_id
  FROM src
),
last AS (
  SELECT parent_hk, hashdiff FROM (
    SELECT parent_hk, hashdiff, row_number() OVER (PARTITION BY parent_hk ORDER BY load_dts DESC) AS rn
    FROM postgresql.dds.sat_lineitem
  ) WHERE rn = 1
)
SELECT h.parent_hk, h.hashdiff, h.quantity, h.extendedprice, h.discount, h.tax, h.returnflag, h.linestatus,
       h.shipdate, h.commitdate, h.receiptdate, h.shipinstruct, h.shipmode, h.comment,
       h.load_dts, 'tpch.tiny.lineitem', h.run_id
FROM hashed h LEFT JOIN last l ON l.parent_hk = h.parent_hk
WHERE l.hashdiff IS NULL OR l.hashdiff <> h.hashdiff;

-- ==== sql/60_sats/90_audit_sats.sql ====
INSERT INTO postgresql.audit.run_events
SELECT rc.run_id, 'DDS_SATELLITES_LOADED', 'dds.sat_region',
       (SELECT count(*) FROM postgresql.stg.region),
       (SELECT count(*) FROM postgresql.dds.sat_region WHERE run_id = rc.run_id), 0,
       current_timestamp(6), NULL, rc.load_mode, rc.batch_date
FROM postgresql.stg.run_context rc;
INSERT INTO postgresql.audit.run_events
SELECT rc.run_id, 'DDS_SATELLITES_LOADED', 'dds.sat_nation',
       (SELECT count(*) FROM postgresql.stg.nation),
       (SELECT count(*) FROM postgresql.dds.sat_nation WHERE run_id = rc.run_id), 0,
       current_timestamp(6), NULL, rc.load_mode, rc.batch_date
FROM postgresql.stg.run_context rc;
INSERT INTO postgresql.audit.run_events
SELECT rc.run_id, 'DDS_SATELLITES_LOADED', 'dds.sat_customer',
       (SELECT count(*) FROM postgresql.stg.customer),
       (SELECT count(*) FROM postgresql.dds.sat_customer WHERE run_id = rc.run_id), 0,
       current_timestamp(6), NULL, rc.load_mode, rc.batch_date
FROM postgresql.stg.run_context rc;
INSERT INTO postgresql.audit.run_events
SELECT rc.run_id, 'DDS_SATELLITES_LOADED', 'dds.sat_supplier',
       (SELECT count(*) FROM postgresql.stg.supplier),
       (SELECT count(*) FROM postgresql.dds.sat_supplier WHERE run_id = rc.run_id), 0,
       current_timestamp(6), NULL, rc.load_mode, rc.batch_date
FROM postgresql.stg.run_context rc;
INSERT INTO postgresql.audit.run_events
SELECT rc.run_id, 'DDS_SATELLITES_LOADED', 'dds.sat_part',
       (SELECT count(*) FROM postgresql.stg.part),
       (SELECT count(*) FROM postgresql.dds.sat_part WHERE run_id = rc.run_id), 0,
       current_timestamp(6), NULL, rc.load_mode, rc.batch_date
FROM postgresql.stg.run_context rc;
INSERT INTO postgresql.audit.run_events
SELECT rc.run_id, 'DDS_SATELLITES_LOADED', 'dds.sat_partsupp',
       (SELECT count(*) FROM postgresql.stg.partsupp),
       (SELECT count(*) FROM postgresql.dds.sat_partsupp WHERE run_id = rc.run_id), 0,
       current_timestamp(6), NULL, rc.load_mode, rc.batch_date
FROM postgresql.stg.run_context rc;
INSERT INTO postgresql.audit.run_events
SELECT rc.run_id, 'DDS_SATELLITES_LOADED', 'dds.sat_order',
       (SELECT count(*) FROM postgresql.stg.orders),
       (SELECT count(*) FROM postgresql.dds.sat_order WHERE run_id = rc.run_id), 0,
       current_timestamp(6), NULL, rc.load_mode, rc.batch_date
FROM postgresql.stg.run_context rc;
INSERT INTO postgresql.audit.run_events
SELECT rc.run_id, 'DDS_SATELLITES_LOADED', 'dds.sat_lineitem',
       (SELECT count(*) FROM postgresql.stg.lineitem),
       (SELECT count(*) FROM postgresql.dds.sat_lineitem WHERE run_id = rc.run_id), 0,
       current_timestamp(6), NULL, rc.load_mode, rc.batch_date
FROM postgresql.stg.run_context rc;

-- ==== sql/70_checks/10_counts.sql ====
-- Счётчики по группам: один UNION на группу, чтобы не превысить лимит стадий Trino.
SELECT 'stg.region' AS object_name, count(*) AS rows FROM postgresql.stg.region
UNION ALL SELECT 'stg.nation', count(*) FROM postgresql.stg.nation
UNION ALL SELECT 'stg.customer', count(*) FROM postgresql.stg.customer
UNION ALL SELECT 'stg.supplier', count(*) FROM postgresql.stg.supplier
UNION ALL SELECT 'stg.part', count(*) FROM postgresql.stg.part
UNION ALL SELECT 'stg.partsupp', count(*) FROM postgresql.stg.partsupp
UNION ALL SELECT 'stg.orders', count(*) FROM postgresql.stg.orders
UNION ALL SELECT 'stg.lineitem', count(*) FROM postgresql.stg.lineitem
ORDER BY 1;

SELECT 'dds.hub_region' AS object_name, count(*) AS rows FROM postgresql.dds.hub_region
UNION ALL SELECT 'dds.hub_nation', count(*) FROM postgresql.dds.hub_nation
UNION ALL SELECT 'dds.hub_customer', count(*) FROM postgresql.dds.hub_customer
UNION ALL SELECT 'dds.hub_supplier', count(*) FROM postgresql.dds.hub_supplier
UNION ALL SELECT 'dds.hub_part', count(*) FROM postgresql.dds.hub_part
UNION ALL SELECT 'dds.hub_order', count(*) FROM postgresql.dds.hub_order
ORDER BY 1;

SELECT 'dds.lnk_nation_region' AS object_name, count(*) AS rows FROM postgresql.dds.lnk_nation_region
UNION ALL SELECT 'dds.lnk_customer_nation', count(*) FROM postgresql.dds.lnk_customer_nation
UNION ALL SELECT 'dds.lnk_supplier_nation', count(*) FROM postgresql.dds.lnk_supplier_nation
UNION ALL SELECT 'dds.lnk_order_customer', count(*) FROM postgresql.dds.lnk_order_customer
UNION ALL SELECT 'dds.lnk_part_supplier', count(*) FROM postgresql.dds.lnk_part_supplier
UNION ALL SELECT 'dds.lnk_lineitem', count(*) FROM postgresql.dds.lnk_lineitem
ORDER BY 1;

SELECT 'dds.sat_region' AS object_name, count(*) AS rows FROM postgresql.dds.sat_region
UNION ALL SELECT 'dds.sat_nation', count(*) FROM postgresql.dds.sat_nation
UNION ALL SELECT 'dds.sat_customer', count(*) FROM postgresql.dds.sat_customer
UNION ALL SELECT 'dds.sat_supplier', count(*) FROM postgresql.dds.sat_supplier
UNION ALL SELECT 'dds.sat_part', count(*) FROM postgresql.dds.sat_part
UNION ALL SELECT 'dds.sat_partsupp', count(*) FROM postgresql.dds.sat_partsupp
UNION ALL SELECT 'dds.sat_order', count(*) FROM postgresql.dds.sat_order
UNION ALL SELECT 'dds.sat_lineitem', count(*) FROM postgresql.dds.sat_lineitem
ORDER BY 1;

-- ==== sql/70_checks/20_reconcile.sql ====
-- Сверка восстановленных отношений с источником. Один INSERT на отношение,
-- чтобы Trino не упёрся в лимит стадий. Ожидание: FULL, если был успешный
-- FULL или текущий режим FULL; иначе успешные DAY и текущая дата.

INSERT INTO postgresql.audit.reconcile_result (run_id, relation, diff_rows, checked_dts)
WITH ctx AS (
  SELECT load_mode, batch_date, run_id FROM postgresql.stg.run_context
),
mode_state AS (
  SELECT EXISTS (
           SELECT 1 FROM postgresql.audit.run_events
           WHERE event = 'COMPLETED' AND load_mode = 'FULL'
         ) OR (SELECT load_mode = 'FULL' FROM ctx) AS is_full
),
days AS (
  SELECT batch_date FROM postgresql.audit.run_events WHERE event = 'COMPLETED' AND load_mode = 'DAY'
  UNION
  SELECT batch_date FROM ctx WHERE load_mode = 'DAY'
),
sel_orders AS (
  SELECT o.orderkey, o.custkey FROM tpch.tiny.orders o
  WHERE (SELECT is_full FROM mode_state) OR o.orderdate IN (SELECT batch_date FROM days)
),
sel_customer AS (
  SELECT c.* FROM tpch.tiny.customer c
  WHERE (SELECT is_full FROM mode_state) OR c.custkey IN (SELECT custkey FROM sel_orders)
),
sel_supplier AS (
  SELECT s.* FROM tpch.tiny.supplier s
  WHERE (SELECT is_full FROM mode_state) OR s.suppkey IN (
    SELECT l.suppkey FROM tpch.tiny.lineitem l
    WHERE (SELECT is_full FROM mode_state) OR l.orderkey IN (SELECT orderkey FROM sel_orders)
  )
),
last_region AS (
  SELECT parent_hk, name, comment FROM (
    SELECT parent_hk, name, comment,
           row_number() OVER (PARTITION BY parent_hk ORDER BY load_dts DESC) AS rn
    FROM postgresql.dds.sat_region
  ) WHERE rn = 1
),
exp_region AS (

  SELECT r.regionkey, r.name, r.comment
  FROM tpch.tiny.region r
  WHERE (SELECT is_full FROM mode_state)
     OR r.regionkey IN (
       SELECT n.regionkey FROM tpch.tiny.nation n
       WHERE (SELECT is_full FROM mode_state)
          OR n.nationkey IN (
            SELECT nationkey FROM sel_customer
            UNION
            SELECT nationkey FROM sel_supplier
          )
     )

),
cur_region AS (

  SELECT h.regionkey, s.name, s.comment
  FROM postgresql.dds.hub_region h
  JOIN last_region s ON s.parent_hk = h.hk

),
diff_region AS (
  (SELECT * FROM exp_region EXCEPT ALL SELECT * FROM cur_region)
  UNION ALL
  (SELECT * FROM cur_region EXCEPT ALL SELECT * FROM exp_region)
)
SELECT (SELECT run_id FROM ctx), 'region', count(*), current_timestamp(6)
FROM diff_region;

INSERT INTO postgresql.audit.reconcile_result (run_id, relation, diff_rows, checked_dts)
WITH ctx AS (
  SELECT load_mode, batch_date, run_id FROM postgresql.stg.run_context
),
mode_state AS (
  SELECT EXISTS (
           SELECT 1 FROM postgresql.audit.run_events
           WHERE event = 'COMPLETED' AND load_mode = 'FULL'
         ) OR (SELECT load_mode = 'FULL' FROM ctx) AS is_full
),
days AS (
  SELECT batch_date FROM postgresql.audit.run_events WHERE event = 'COMPLETED' AND load_mode = 'DAY'
  UNION
  SELECT batch_date FROM ctx WHERE load_mode = 'DAY'
),
sel_orders AS (
  SELECT o.orderkey, o.custkey FROM tpch.tiny.orders o
  WHERE (SELECT is_full FROM mode_state) OR o.orderdate IN (SELECT batch_date FROM days)
),
sel_customer AS (
  SELECT c.* FROM tpch.tiny.customer c
  WHERE (SELECT is_full FROM mode_state) OR c.custkey IN (SELECT custkey FROM sel_orders)
),
sel_supplier AS (
  SELECT s.* FROM tpch.tiny.supplier s
  WHERE (SELECT is_full FROM mode_state) OR s.suppkey IN (
    SELECT l.suppkey FROM tpch.tiny.lineitem l
    WHERE (SELECT is_full FROM mode_state) OR l.orderkey IN (SELECT orderkey FROM sel_orders)
  )
),
last_nation AS (
  SELECT parent_hk, name, comment FROM (
    SELECT parent_hk, name, comment,
           row_number() OVER (PARTITION BY parent_hk ORDER BY load_dts DESC) AS rn
    FROM postgresql.dds.sat_nation
  ) WHERE rn = 1
),
exp_nation AS (

  SELECT n.nationkey, n.name, n.regionkey, n.comment
  FROM tpch.tiny.nation n
  WHERE (SELECT is_full FROM mode_state)
     OR n.nationkey IN (
       SELECT nationkey FROM sel_customer
       UNION
       SELECT nationkey FROM sel_supplier
     )

),
cur_nation AS (

  SELECT n.nationkey, s.name, r.regionkey, s.comment
  FROM postgresql.dds.hub_nation n
  JOIN last_nation s ON s.parent_hk = n.hk
  JOIN postgresql.dds.lnk_nation_region l ON l.nation_hk = n.hk
  JOIN postgresql.dds.hub_region r ON r.hk = l.region_hk

),
diff_nation AS (
  (SELECT * FROM exp_nation EXCEPT ALL SELECT * FROM cur_nation)
  UNION ALL
  (SELECT * FROM cur_nation EXCEPT ALL SELECT * FROM exp_nation)
)
SELECT (SELECT run_id FROM ctx), 'nation', count(*), current_timestamp(6)
FROM diff_nation;

INSERT INTO postgresql.audit.reconcile_result (run_id, relation, diff_rows, checked_dts)
WITH ctx AS (
  SELECT load_mode, batch_date, run_id FROM postgresql.stg.run_context
),
mode_state AS (
  SELECT EXISTS (
           SELECT 1 FROM postgresql.audit.run_events
           WHERE event = 'COMPLETED' AND load_mode = 'FULL'
         ) OR (SELECT load_mode = 'FULL' FROM ctx) AS is_full
),
days AS (
  SELECT batch_date FROM postgresql.audit.run_events WHERE event = 'COMPLETED' AND load_mode = 'DAY'
  UNION
  SELECT batch_date FROM ctx WHERE load_mode = 'DAY'
),
sel_orders AS (
  SELECT o.orderkey, o.custkey FROM tpch.tiny.orders o
  WHERE (SELECT is_full FROM mode_state) OR o.orderdate IN (SELECT batch_date FROM days)
),
last_customer AS (
  SELECT parent_hk, name, address, phone, acctbal, mktsegment, comment FROM (
    SELECT parent_hk, name, address, phone, acctbal, mktsegment, comment,
           row_number() OVER (PARTITION BY parent_hk ORDER BY load_dts DESC) AS rn
    FROM postgresql.dds.sat_customer
  ) WHERE rn = 1
),
exp_customer AS (

  SELECT c.custkey, c.name, c.address, c.nationkey, c.phone,
         CAST(c.acctbal AS DECIMAL(18,2)) AS acctbal, c.mktsegment, c.comment
  FROM tpch.tiny.customer c
  WHERE (SELECT is_full FROM mode_state)
     OR c.custkey IN (SELECT custkey FROM sel_orders)

),
cur_customer AS (

  SELECT c.custkey, s.name, s.address, n.nationkey, s.phone, s.acctbal, s.mktsegment, s.comment
  FROM postgresql.dds.hub_customer c
  JOIN last_customer s ON s.parent_hk = c.hk
  JOIN postgresql.dds.lnk_customer_nation l ON l.customer_hk = c.hk
  JOIN postgresql.dds.hub_nation n ON n.hk = l.nation_hk

),
diff_customer AS (
  (SELECT * FROM exp_customer EXCEPT ALL SELECT * FROM cur_customer)
  UNION ALL
  (SELECT * FROM cur_customer EXCEPT ALL SELECT * FROM exp_customer)
)
SELECT (SELECT run_id FROM ctx), 'customer', count(*), current_timestamp(6)
FROM diff_customer;

INSERT INTO postgresql.audit.reconcile_result (run_id, relation, diff_rows, checked_dts)
WITH ctx AS (
  SELECT load_mode, batch_date, run_id FROM postgresql.stg.run_context
),
mode_state AS (
  SELECT EXISTS (
           SELECT 1 FROM postgresql.audit.run_events
           WHERE event = 'COMPLETED' AND load_mode = 'FULL'
         ) OR (SELECT load_mode = 'FULL' FROM ctx) AS is_full
),
days AS (
  SELECT batch_date FROM postgresql.audit.run_events WHERE event = 'COMPLETED' AND load_mode = 'DAY'
  UNION
  SELECT batch_date FROM ctx WHERE load_mode = 'DAY'
),
sel_orders AS (
  SELECT o.orderkey, o.custkey FROM tpch.tiny.orders o
  WHERE (SELECT is_full FROM mode_state) OR o.orderdate IN (SELECT batch_date FROM days)
),
sel_lineitem AS (
  SELECT l.* FROM tpch.tiny.lineitem l
  WHERE (SELECT is_full FROM mode_state) OR l.orderkey IN (SELECT orderkey FROM sel_orders)
),
last_supplier AS (
  SELECT parent_hk, name, address, phone, acctbal, comment FROM (
    SELECT parent_hk, name, address, phone, acctbal, comment,
           row_number() OVER (PARTITION BY parent_hk ORDER BY load_dts DESC) AS rn
    FROM postgresql.dds.sat_supplier
  ) WHERE rn = 1
),
exp_supplier AS (

  SELECT s.suppkey, s.name, s.address, s.nationkey, s.phone,
         CAST(s.acctbal AS DECIMAL(18,2)) AS acctbal, s.comment
  FROM tpch.tiny.supplier s
  WHERE (SELECT is_full FROM mode_state)
     OR s.suppkey IN (SELECT suppkey FROM sel_lineitem)

),
cur_supplier AS (

  SELECT s.suppkey, a.name, a.address, n.nationkey, a.phone, a.acctbal, a.comment
  FROM postgresql.dds.hub_supplier s
  JOIN last_supplier a ON a.parent_hk = s.hk
  JOIN postgresql.dds.lnk_supplier_nation l ON l.supplier_hk = s.hk
  JOIN postgresql.dds.hub_nation n ON n.hk = l.nation_hk

),
diff_supplier AS (
  (SELECT * FROM exp_supplier EXCEPT ALL SELECT * FROM cur_supplier)
  UNION ALL
  (SELECT * FROM cur_supplier EXCEPT ALL SELECT * FROM exp_supplier)
)
SELECT (SELECT run_id FROM ctx), 'supplier', count(*), current_timestamp(6)
FROM diff_supplier;

INSERT INTO postgresql.audit.reconcile_result (run_id, relation, diff_rows, checked_dts)
WITH ctx AS (
  SELECT load_mode, batch_date, run_id FROM postgresql.stg.run_context
),
mode_state AS (
  SELECT EXISTS (
           SELECT 1 FROM postgresql.audit.run_events
           WHERE event = 'COMPLETED' AND load_mode = 'FULL'
         ) OR (SELECT load_mode = 'FULL' FROM ctx) AS is_full
),
days AS (
  SELECT batch_date FROM postgresql.audit.run_events WHERE event = 'COMPLETED' AND load_mode = 'DAY'
  UNION
  SELECT batch_date FROM ctx WHERE load_mode = 'DAY'
),
sel_orders AS (
  SELECT o.orderkey, o.custkey FROM tpch.tiny.orders o
  WHERE (SELECT is_full FROM mode_state) OR o.orderdate IN (SELECT batch_date FROM days)
),
sel_lineitem AS (
  SELECT l.* FROM tpch.tiny.lineitem l
  WHERE (SELECT is_full FROM mode_state) OR l.orderkey IN (SELECT orderkey FROM sel_orders)
),
last_part AS (
  SELECT parent_hk, name, mfgr, brand, type, size, container, retailprice, comment FROM (
    SELECT parent_hk, name, mfgr, brand, type, size, container, retailprice, comment,
           row_number() OVER (PARTITION BY parent_hk ORDER BY load_dts DESC) AS rn
    FROM postgresql.dds.sat_part
  ) WHERE rn = 1
),
exp_part AS (

  SELECT p.partkey, p.name, p.mfgr, p.brand, p.type, p.size, p.container,
         CAST(p.retailprice AS DECIMAL(18,2)) AS retailprice, p.comment
  FROM tpch.tiny.part p
  WHERE (SELECT is_full FROM mode_state)
     OR p.partkey IN (SELECT partkey FROM sel_lineitem)

),
cur_part AS (

  SELECT p.partkey, s.name, s.mfgr, s.brand, s.type, s.size, s.container, s.retailprice, s.comment
  FROM postgresql.dds.hub_part p
  JOIN last_part s ON s.parent_hk = p.hk

),
diff_part AS (
  (SELECT * FROM exp_part EXCEPT ALL SELECT * FROM cur_part)
  UNION ALL
  (SELECT * FROM cur_part EXCEPT ALL SELECT * FROM exp_part)
)
SELECT (SELECT run_id FROM ctx), 'part', count(*), current_timestamp(6)
FROM diff_part;

INSERT INTO postgresql.audit.reconcile_result (run_id, relation, diff_rows, checked_dts)
WITH ctx AS (
  SELECT load_mode, batch_date, run_id FROM postgresql.stg.run_context
),
mode_state AS (
  SELECT EXISTS (
           SELECT 1 FROM postgresql.audit.run_events
           WHERE event = 'COMPLETED' AND load_mode = 'FULL'
         ) OR (SELECT load_mode = 'FULL' FROM ctx) AS is_full
),
days AS (
  SELECT batch_date FROM postgresql.audit.run_events WHERE event = 'COMPLETED' AND load_mode = 'DAY'
  UNION
  SELECT batch_date FROM ctx WHERE load_mode = 'DAY'
),
sel_orders AS (
  SELECT o.orderkey, o.custkey FROM tpch.tiny.orders o
  WHERE (SELECT is_full FROM mode_state) OR o.orderdate IN (SELECT batch_date FROM days)
),
sel_lineitem AS (
  SELECT l.* FROM tpch.tiny.lineitem l
  WHERE (SELECT is_full FROM mode_state) OR l.orderkey IN (SELECT orderkey FROM sel_orders)
),
last_partsupp AS (
  SELECT parent_hk, availqty, supplycost, comment FROM (
    SELECT parent_hk, availqty, supplycost, comment,
           row_number() OVER (PARTITION BY parent_hk ORDER BY load_dts DESC) AS rn
    FROM postgresql.dds.sat_partsupp
  ) WHERE rn = 1
),
exp_partsupp AS (

  SELECT ps.partkey, ps.suppkey, ps.availqty,
         CAST(ps.supplycost AS DECIMAL(18,2)) AS supplycost, ps.comment
  FROM tpch.tiny.partsupp ps
  WHERE (SELECT is_full FROM mode_state)
     OR EXISTS (
       SELECT 1 FROM sel_lineitem l
       WHERE l.partkey = ps.partkey AND l.suppkey = ps.suppkey
     )

),
cur_partsupp AS (

  SELECT p.partkey, s.suppkey, ps.availqty, ps.supplycost, ps.comment
  FROM postgresql.dds.lnk_part_supplier l
  JOIN postgresql.dds.hub_part p ON p.hk = l.part_hk
  JOIN postgresql.dds.hub_supplier s ON s.hk = l.supplier_hk
  JOIN last_partsupp ps ON ps.parent_hk = l.hk

),
diff_partsupp AS (
  (SELECT * FROM exp_partsupp EXCEPT ALL SELECT * FROM cur_partsupp)
  UNION ALL
  (SELECT * FROM cur_partsupp EXCEPT ALL SELECT * FROM exp_partsupp)
)
SELECT (SELECT run_id FROM ctx), 'partsupp', count(*), current_timestamp(6)
FROM diff_partsupp;

INSERT INTO postgresql.audit.reconcile_result (run_id, relation, diff_rows, checked_dts)
WITH ctx AS (
  SELECT load_mode, batch_date, run_id FROM postgresql.stg.run_context
),
mode_state AS (
  SELECT EXISTS (
           SELECT 1 FROM postgresql.audit.run_events
           WHERE event = 'COMPLETED' AND load_mode = 'FULL'
         ) OR (SELECT load_mode = 'FULL' FROM ctx) AS is_full
),
days AS (
  SELECT batch_date FROM postgresql.audit.run_events WHERE event = 'COMPLETED' AND load_mode = 'DAY'
  UNION
  SELECT batch_date FROM ctx WHERE load_mode = 'DAY'
),
sel_orders AS (
  SELECT o.orderkey, o.custkey FROM tpch.tiny.orders o
  WHERE (SELECT is_full FROM mode_state) OR o.orderdate IN (SELECT batch_date FROM days)
),
last_order AS (
  SELECT parent_hk, orderstatus, totalprice, orderdate, orderpriority, clerk, shippriority, comment FROM (
    SELECT parent_hk, orderstatus, totalprice, orderdate, orderpriority, clerk, shippriority, comment,
           row_number() OVER (PARTITION BY parent_hk ORDER BY load_dts DESC) AS rn
    FROM postgresql.dds.sat_order
  ) WHERE rn = 1
),
exp_orders AS (

  SELECT o.orderkey, o.custkey, o.orderstatus, CAST(o.totalprice AS DECIMAL(18,2)) AS totalprice,
         o.orderdate, o.orderpriority, o.clerk, o.shippriority, o.comment
  FROM tpch.tiny.orders o
  WHERE (SELECT is_full FROM mode_state)
     OR o.orderdate IN (SELECT batch_date FROM days)

),
cur_orders AS (

  SELECT o.orderkey, c.custkey, s.orderstatus, s.totalprice, s.orderdate, s.orderpriority,
         s.clerk, s.shippriority, s.comment
  FROM postgresql.dds.hub_order o
  JOIN last_order s ON s.parent_hk = o.hk
  JOIN postgresql.dds.lnk_order_customer l ON l.order_hk = o.hk
  JOIN postgresql.dds.hub_customer c ON c.hk = l.customer_hk

),
diff_orders AS (
  (SELECT * FROM exp_orders EXCEPT ALL SELECT * FROM cur_orders)
  UNION ALL
  (SELECT * FROM cur_orders EXCEPT ALL SELECT * FROM exp_orders)
)
SELECT (SELECT run_id FROM ctx), 'orders', count(*), current_timestamp(6)
FROM diff_orders;

INSERT INTO postgresql.audit.reconcile_result (run_id, relation, diff_rows, checked_dts)
WITH ctx AS (
  SELECT load_mode, batch_date, run_id FROM postgresql.stg.run_context
),
mode_state AS (
  SELECT EXISTS (
           SELECT 1 FROM postgresql.audit.run_events
           WHERE event = 'COMPLETED' AND load_mode = 'FULL'
         ) OR (SELECT load_mode = 'FULL' FROM ctx) AS is_full
),
days AS (
  SELECT batch_date FROM postgresql.audit.run_events WHERE event = 'COMPLETED' AND load_mode = 'DAY'
  UNION
  SELECT batch_date FROM ctx WHERE load_mode = 'DAY'
),
sel_orders AS (
  SELECT o.orderkey, o.custkey FROM tpch.tiny.orders o
  WHERE (SELECT is_full FROM mode_state) OR o.orderdate IN (SELECT batch_date FROM days)
),
sel_lineitem AS (
  SELECT l.* FROM tpch.tiny.lineitem l
  WHERE (SELECT is_full FROM mode_state) OR l.orderkey IN (SELECT orderkey FROM sel_orders)
),
last_lineitem AS (
  SELECT parent_hk, quantity, extendedprice, discount, tax, returnflag, linestatus,
         shipdate, commitdate, receiptdate, shipinstruct, shipmode, comment FROM (
    SELECT parent_hk, quantity, extendedprice, discount, tax, returnflag, linestatus,
           shipdate, commitdate, receiptdate, shipinstruct, shipmode, comment,
           row_number() OVER (PARTITION BY parent_hk ORDER BY load_dts DESC) AS rn
    FROM postgresql.dds.sat_lineitem
  ) WHERE rn = 1
),
exp_lineitem AS (

  SELECT l.orderkey, l.partkey, l.suppkey, l.linenumber,
         CAST(l.quantity AS DECIMAL(18,2)) AS quantity,
         CAST(l.extendedprice AS DECIMAL(18,2)) AS extendedprice,
         CAST(l.discount AS DECIMAL(18,2)) AS discount,
         CAST(l.tax AS DECIMAL(18,2)) AS tax,
         l.returnflag, l.linestatus, l.shipdate, l.commitdate, l.receiptdate,
         l.shipinstruct, l.shipmode, l.comment
  FROM sel_lineitem l

),
cur_lineitem AS (

  SELECT o.orderkey, p.partkey, s.suppkey, l.linenumber,
         li.quantity, li.extendedprice, li.discount, li.tax, li.returnflag, li.linestatus,
         li.shipdate, li.commitdate, li.receiptdate, li.shipinstruct, li.shipmode, li.comment
  FROM postgresql.dds.lnk_lineitem l
  JOIN postgresql.dds.hub_order o ON o.hk = l.order_hk
  JOIN postgresql.dds.hub_part p ON p.hk = l.part_hk
  JOIN postgresql.dds.hub_supplier s ON s.hk = l.supplier_hk
  JOIN last_lineitem li ON li.parent_hk = l.hk

),
diff_lineitem AS (
  (SELECT * FROM exp_lineitem EXCEPT ALL SELECT * FROM cur_lineitem)
  UNION ALL
  (SELECT * FROM cur_lineitem EXCEPT ALL SELECT * FROM exp_lineitem)
)
SELECT (SELECT run_id FROM ctx), 'lineitem', count(*), current_timestamp(6)
FROM diff_lineitem;

-- Остановка при любом расхождении; при успехе результат 1.
SELECT CAST(MAX(CASE WHEN diff_rows = 0 THEN '1' ELSE 'RECONCILIATION FAILED' END) AS BIGINT)
FROM postgresql.audit.reconcile_result
WHERE run_id = (SELECT run_id FROM postgresql.stg.run_context);

-- ==== sql/70_checks/40_constraints.sql ====
-- Фактические физические ограничения схемы dds из каталога PostgreSQL.
SELECT * FROM TABLE(postgresql.system.query(query => '
  SELECT c.conname, c.contype,
         c.conrelid::regclass::text AS table_name,
         pg_get_constraintdef(c.oid) AS definition
  FROM pg_constraint c
  JOIN pg_namespace n ON n.oid = c.connamespace
  WHERE n.nspname = ''dds''
  ORDER BY table_name, c.conname
'));

-- ==== sql/80_demo/10_profit_q9.sql ====
-- Q9: прибыль по стране поставщика и году заказа.
WITH last_order AS (
  SELECT parent_hk, orderdate FROM (
    SELECT parent_hk, orderdate, row_number() OVER (PARTITION BY parent_hk ORDER BY load_dts DESC) AS rn
    FROM postgresql.dds.sat_order
  ) WHERE rn = 1
),
last_part AS (
  SELECT parent_hk, name FROM (
    SELECT parent_hk, name, row_number() OVER (PARTITION BY parent_hk ORDER BY load_dts DESC) AS rn
    FROM postgresql.dds.sat_part
  ) WHERE rn = 1
),
last_partsupp AS (
  SELECT parent_hk, supplycost FROM (
    SELECT parent_hk, supplycost, row_number() OVER (PARTITION BY parent_hk ORDER BY load_dts DESC) AS rn
    FROM postgresql.dds.sat_partsupp
  ) WHERE rn = 1
),
last_lineitem AS (
  SELECT parent_hk, quantity, extendedprice, discount FROM (
    SELECT parent_hk, quantity, extendedprice, discount,
           row_number() OVER (PARTITION BY parent_hk ORDER BY load_dts DESC) AS rn
    FROM postgresql.dds.sat_lineitem
  ) WHERE rn = 1
),
last_nation AS (
  SELECT parent_hk, name FROM (
    SELECT parent_hk, name, row_number() OVER (PARTITION BY parent_hk ORDER BY load_dts DESC) AS rn
    FROM postgresql.dds.sat_nation
  ) WHERE rn = 1
),
last_region AS (
  SELECT parent_hk, name FROM (
    SELECT parent_hk, name, row_number() OVER (PARTITION BY parent_hk ORDER BY load_dts DESC) AS rn
    FROM postgresql.dds.sat_region
  ) WHERE rn = 1
),
dds_q9 AS (
  SELECT sn.name AS nation,
         CAST(extract(year FROM so.orderdate) AS INTEGER) AS o_year,
         CAST(sum(sl.extendedprice * (1 - sl.discount) - ps.supplycost * sl.quantity) AS DECIMAL(38,2)) AS amount
  FROM postgresql.dds.lnk_lineitem li
  JOIN last_lineitem sl ON sl.parent_hk = li.hk
  JOIN postgresql.dds.hub_order ho ON ho.hk = li.order_hk
  JOIN last_order so ON so.parent_hk = ho.hk
  JOIN postgresql.dds.hub_part hp ON hp.hk = li.part_hk
  JOIN last_part sp ON sp.parent_hk = hp.hk
  JOIN postgresql.dds.hub_supplier hs ON hs.hk = li.supplier_hk
  JOIN postgresql.dds.lnk_part_supplier lps
    ON lps.part_hk = li.part_hk AND lps.supplier_hk = li.supplier_hk
  JOIN last_partsupp ps ON ps.parent_hk = lps.hk
  JOIN postgresql.dds.lnk_supplier_nation lsn ON lsn.supplier_hk = hs.hk
  JOIN postgresql.dds.hub_nation hn ON hn.hk = lsn.nation_hk
  JOIN last_nation sn ON sn.parent_hk = hn.hk
  JOIN postgresql.dds.lnk_nation_region lnr ON lnr.nation_hk = hn.hk
  JOIN postgresql.dds.hub_region hr ON hr.hk = lnr.region_hk
  JOIN last_region sr ON sr.parent_hk = hr.hk
  WHERE sr.name = 'EUROPE' AND sp.name LIKE '%green%'
  GROUP BY sn.name, extract(year FROM so.orderdate)
),
src_q9 AS (
  SELECT n.name AS nation,
         CAST(extract(year FROM o.orderdate) AS INTEGER) AS o_year,
         CAST(sum(CAST(l.extendedprice AS DECIMAL(18,2)) * (1 - CAST(l.discount AS DECIMAL(18,2)))
                  - CAST(ps.supplycost AS DECIMAL(18,2)) * CAST(l.quantity AS DECIMAL(18,2)))
              AS DECIMAL(38,2)) AS amount
  FROM tpch.tiny.part p
  JOIN tpch.tiny.lineitem l ON p.partkey = l.partkey
  JOIN tpch.tiny.supplier s ON s.suppkey = l.suppkey
  JOIN tpch.tiny.partsupp ps ON ps.partkey = l.partkey AND ps.suppkey = l.suppkey
  JOIN tpch.tiny.orders o ON o.orderkey = l.orderkey
  JOIN tpch.tiny.nation n ON s.nationkey = n.nationkey
  JOIN tpch.tiny.region r ON n.regionkey = r.regionkey
  WHERE r.name = 'EUROPE' AND p.name LIKE '%green%'
  GROUP BY n.name, extract(year FROM o.orderdate)
),
diff AS (
  (SELECT * FROM src_q9 EXCEPT ALL SELECT * FROM dds_q9)
  UNION ALL
  (SELECT * FROM dds_q9 EXCEPT ALL SELECT * FROM src_q9)
)
SELECT 'dds' AS side, nation, o_year, amount FROM dds_q9
UNION ALL
SELECT 'source', nation, o_year, amount FROM src_q9
UNION ALL
SELECT 'compare_diff_rows', CAST(NULL AS varchar), CAST(NULL AS integer), CAST(count(*) AS DECIMAL(38,2)) FROM diff
ORDER BY side, nation, o_year;

-- ==== sql/80_demo/20_history_versions.sql ====
-- История изменения закупочной цены пары (partkey, suppkey).
WITH versions AS (
  SELECT v.parent_hk, v.load_dts, v.run_id, v.availqty, v.supplycost,
         lead(v.load_dts) OVER (PARTITION BY v.parent_hk ORDER BY v.load_dts) AS valid_to
  FROM postgresql.dds.sat_partsupp v
)
SELECT p.partkey, s.suppkey, v.load_dts, v.valid_to, v.availqty, v.supplycost, v.run_id
FROM versions v
JOIN postgresql.dds.lnk_part_supplier l ON l.hk = v.parent_hk
JOIN postgresql.dds.hub_part p ON p.hk = l.part_hk
JOIN postgresql.dds.hub_supplier s ON s.hk = l.supplier_hk
WHERE v.parent_hk IN (
  SELECT parent_hk FROM postgresql.dds.sat_partsupp
  GROUP BY parent_hk HAVING count(*) > 1
)
ORDER BY p.partkey, s.suppkey, v.load_dts;

-- ==== sql/80_demo/30_trace_lineitem.sql ====
-- Трассировка одной позиции: от заказа и детали до цены пары и run_id звеньев.
WITH last_order AS (
  SELECT parent_hk, orderdate FROM (
    SELECT parent_hk, orderdate, row_number() OVER (PARTITION BY parent_hk ORDER BY load_dts DESC) AS rn
    FROM postgresql.dds.sat_order
  ) WHERE rn = 1
),
last_part AS (
  SELECT parent_hk, name FROM (
    SELECT parent_hk, name, row_number() OVER (PARTITION BY parent_hk ORDER BY load_dts DESC) AS rn
    FROM postgresql.dds.sat_part
  ) WHERE rn = 1
),
last_partsupp AS (
  SELECT parent_hk, supplycost, run_id, load_dts FROM (
    SELECT parent_hk, supplycost, run_id, load_dts,
           row_number() OVER (PARTITION BY parent_hk ORDER BY load_dts DESC) AS rn
    FROM postgresql.dds.sat_partsupp
  ) WHERE rn = 1
),
last_nation AS (
  SELECT parent_hk, name FROM (
    SELECT parent_hk, name, row_number() OVER (PARTITION BY parent_hk ORDER BY load_dts DESC) AS rn
    FROM postgresql.dds.sat_nation
  ) WHERE rn = 1
),
last_region AS (
  SELECT parent_hk, name FROM (
    SELECT parent_hk, name, row_number() OVER (PARTITION BY parent_hk ORDER BY load_dts DESC) AS rn
    FROM postgresql.dds.sat_region
  ) WHERE rn = 1
),
last_lineitem AS (
  SELECT parent_hk, quantity, extendedprice, discount, run_id, load_dts FROM (
    SELECT parent_hk, quantity, extendedprice, discount, run_id, load_dts,
           row_number() OVER (PARTITION BY parent_hk ORDER BY load_dts DESC) AS rn
    FROM postgresql.dds.sat_lineitem
  ) WHERE rn = 1
)
SELECT o.orderkey, l.linenumber, p.partkey, s.suppkey,
       so.orderdate, sp.name AS part_name, sn.name AS supplier_nation, sr.name AS supplier_region,
       sl.quantity, sl.extendedprice, sl.discount, ps.supplycost,
       l.record_source AS link_record_source, l.run_id AS link_run_id, l.load_dts AS link_load_dts,
       sl.run_id AS lineitem_sat_run_id, sl.load_dts AS lineitem_sat_load_dts,
       ps.run_id AS partsupp_sat_run_id, ps.load_dts AS partsupp_sat_load_dts
FROM postgresql.dds.lnk_lineitem l
JOIN postgresql.dds.hub_order o ON o.hk = l.order_hk
JOIN postgresql.dds.hub_part p ON p.hk = l.part_hk
JOIN postgresql.dds.hub_supplier s ON s.hk = l.supplier_hk
JOIN postgresql.dds.lnk_part_supplier lps
  ON lps.part_hk = l.part_hk AND lps.supplier_hk = l.supplier_hk
JOIN postgresql.dds.lnk_supplier_nation lsn ON lsn.supplier_hk = s.hk
JOIN postgresql.dds.hub_nation hn ON hn.hk = lsn.nation_hk
JOIN postgresql.dds.lnk_nation_region lnr ON lnr.nation_hk = hn.hk
JOIN postgresql.dds.hub_region hr ON hr.hk = lnr.region_hk
JOIN last_order so ON so.parent_hk = o.hk
JOIN last_part sp ON sp.parent_hk = p.hk
JOIN last_partsupp ps ON ps.parent_hk = lps.hk
JOIN last_nation sn ON sn.parent_hk = hn.hk
JOIN last_region sr ON sr.parent_hk = hr.hk
JOIN last_lineitem sl ON sl.parent_hk = l.hk
WHERE sp.name LIKE '%green%' AND sr.name = 'EUROPE'
ORDER BY o.orderkey, l.linenumber
LIMIT 1;

-- ==== sql/70_checks/90_finalize.sql ====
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
