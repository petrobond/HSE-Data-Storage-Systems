# Implementation Plan

[Overview]
Реализовать модуль 2 (DDS/Data Vault на Trino и PostgreSQL) по исходному заданию `module-2-final/docs/task/module-2-final-task.txt` и документам `module-2-final/docs/PLAN.md`, `SPEC.md` и `ACCEPTANCE.md`: собрать повторяемый стенд, модель из 20 таблиц (6 хабов, 6 линков, 8 сателлитов), загрузку FULL и DAY из `tpch.tiny` и единый сдаваемый SQL-файл с проверками.

Контекст. В `module-2-final` сейчас только документация 0.1 и исходное задание; кода, Compose и тестов нет. Compose из ЛМС в репозитории отсутствует, поэтому стенд восстанавливается по резервной конфигурации. Работы ведутся в ветке `release/1.0` (текущая); слияние в `dev`/`main` — только по команде пользователя. Эталон инженерных соглашений — `module-1-final` (Makefile, `src/lib`, `tests/run_tests.py`, `scripts/collect_evidence.py`, CI, `.gitignore`), но инструменты меняются: Greenplum/psql → Trino + PostgreSQL, Kaggle → TPC-H `tiny`.

Объём:
- локальный Docker-стенд Trino 484 + PostgreSQL 16 с каталогом `postgresql` и TPC-H;
- DDL 20 таблиц DDS, физические PK/UNIQUE/FK через `postgresql.system.execute` (режим `logical` как fallback);
- staging текущего пакета, проверки входа, загрузка хабов → линков → сателлитов, аудит запусков и отказов;
- полная загрузка (FULL) и загрузка дня (DAY) с единственным блоком параметров и без ветвления кода;
- контрольные запросы: восстановление 8 отношений, сверка `EXCEPT ALL` в обе стороны, Q9 по прибыли, история версий, трассировка одной позиции, список ограничений;
- детерминированная сборка одного UTF-8 SQL в `dist/` и проверка его в чистом окружении;
- тесты M1–M3, D1–D3, F1–F3, J1–J5, X1–X5, P1; X6 — опционально и не входит в критерий успеха;
- свидетельства в `docs/evidence/`, CI в корне репозитория, README и обновление SPEC до 1.0.

Подход. Все чтения источника и записи DDS идут через Trino; PostgreSQL хранит схемы `stg`, `dds`, `audit`. Хеши считаются в SQL (`sha256` + `to_utf8` + `to_hex`), эталон пересчитывается независимо на Python `hashlib`. Один и тот же SQL обслуживает FULL и DAY: режим и дата лежат в одной строке `stg.run_context`, а staging-запросы используют условия вида `режим='FULL' OR зависимость`. Python-инструменты используют только стандартную библиотеку (HTTP REST Trino через `urllib`), поэтому не зависят от колёс драйверов на Python 3.14. Сборка не содержит времени и путей, поэтому SHA-256 воспроизводим.

Ограничения и риски: неизвестный стенд курса (проверяем на своём Trino 484; в шапке файла фиксируются версии и каталог); `system.execute` может быть запрещён (тогда `make build CONSTRAINTS=logical`); один процесс записи на схему; TPC-H `tiny` статичен, история демонстрируется на управляемом fixture в отдельном Trino-инстансе; `DOUBLE` источника канонизируется в `DECIMAL(18,2)` с проверкой диапазона и допуска.

[Types]

## 1. Пространства имён и константы

| Имя | Значение | Назначение |
|---|---|---|
| Каталог источника | `tpch` | TPC-H коннектор, схема `tiny` |
| Снимок (snapshot id) | `tpch.tiny` | Входит в хеши; фиксируется в отчётах |
| Целевой каталог | `postgresql` | PostgreSQL коннектор; имя можно заменить при сборке (`--catalog`) |
| Схемы | `stg`, `dds`, `audit` | Пакет, хранилище, журналы |
| Версия формата хеша | `v1` | Кодируется как значение (`2:v1`) |
| Режимы | `FULL`, `DAY` | Пара в `stg.run_context` |
| Версия проекта | `1.0.0` | `VERSION`, шапка файла |

## 2. Детерминированные ключи и hashdiff (M3)

Кодирование значения: `enc(v) = <длина UTF-8 в байтах>:<v>`; `enc(NULL)` в ключе запрещён; для описательных полей `NULL` кодируется литералом `N;`, пустая строка — `0:`. Числовые ключи сериализуются без ведущих нулей (`CAST(... AS BIGINT)`), строки — без обрезки и смены регистра, даты — ISO.

`hk = lower(to_hex(sha256(to_utf8(enc('v1') || enc('tpch.tiny') || enc(<имя сущности>) || enc(v1) || ...))))`, ровно 64 hex-символа. Имя сущности — имя хаба или линка; для внешнего ключа всегда имя родительского хаба. Контрольный пример (проверен `hashlib`): вход `2:v1` + `9:tpch.tiny` + `9:hub_order` + `3:100` даёт `b34a9f8aa6b9e2ad25c42c3afcdf39013a7a329e5cfc4bc22e99f39b89a28393`.

Порядок идентификаторов в `hk`:

| Сущность | Идентификаторы по порядку |
|---|---|
| `hub_region` / `hub_nation` | regionkey / nationkey |
| `hub_customer` / `hub_supplier` / `hub_part` / `hub_order` | custkey / suppkey / partkey / orderkey |
| `lnk_nation_region` | nationkey, regionkey |
| `lnk_customer_nation` | custkey, nationkey |
| `lnk_supplier_nation` | suppkey, nationkey |
| `lnk_order_customer` | orderkey, custkey |
| `lnk_part_supplier` | partkey, suppkey |
| `lnk_lineitem` | orderkey, partkey, suppkey, linenumber |

`hashdiff = lower(to_hex(sha256(to_utf8(enc('v1') || enc(<имя сателлита>) || enc(f1) || ...))))`, поля — в порядке таблицы M1; денежные и количественные поля канонизируются `CAST(x AS DECIMAL(18,2))`, целые — `CAST(x AS BIGINT/INTEGER)`, даты — ISO через `CAST(date AS VARCHAR)`, строки — без обрезки и смены регистра. Время и `run_id` в hashdiff не входят. Одинаковый hashdiff у разных родителей допустим; одинаковый `hk` у разных наборов идентификаторов останавливает запуск (guard).

При вычислении значений в SQL используется единый шаблон: `lower(to_hex(sha256(to_utf8(concat(...)))))`, где каждый компонент собран как `CAST(length(to_utf8(CAST(v AS varchar))) AS varchar) || ':' || CAST(v AS varchar)`; шаблон повторяется в модулях дословно (Trino не поддерживает хранимые функции в PostgreSQL-каталоге), корректность контролируется тестом M3.

## 3. Таблицы DDS (20)

Общие колонки всех таблиц: `load_dts TIMESTAMP(6) WITH TIME ZONE NOT NULL`, `record_source VARCHAR(64) NOT NULL`, `run_id VARCHAR(36) NOT NULL`. Хабы и линки: `hk VARCHAR(64) NOT NULL` + PK; бизнес-ключи `BIGINT NOT NULL` (в `lnk_lineitem` дополнительно `linenumber INTEGER NOT NULL`); `UNIQUE` бизнес-ключа хаба; внешние ключи — `hk`-колонки.

| Таблица | Специфичные колонки (кроме общих) |
|---|---|
| `dds.hub_region` | `hk`, `regionkey BIGINT` |
| `dds.hub_nation` | `hk`, `nationkey BIGINT` |
| `dds.hub_customer` | `hk`, `custkey BIGINT` |
| `dds.hub_supplier` | `hk`, `suppkey BIGINT` |
| `dds.hub_part` | `hk`, `partkey BIGINT` |
| `dds.hub_order` | `hk`, `orderkey BIGINT` |
| `dds.lnk_nation_region` | `hk`, `nation_hk`, `region_hk`; UNIQUE(`nation_hk`) |
| `dds.lnk_customer_nation` | `hk`, `customer_hk`, `nation_hk`; UNIQUE(`customer_hk`) |
| `dds.lnk_supplier_nation` | `hk`, `supplier_hk`, `nation_hk`; UNIQUE(`supplier_hk`) |
| `dds.lnk_order_customer` | `hk`, `order_hk`, `customer_hk`; UNIQUE(`order_hk`) |
| `dds.lnk_part_supplier` | `hk`, `part_hk`, `supplier_hk`; UNIQUE(`part_hk`,`supplier_hk`) |
| `dds.lnk_lineitem` | `hk`, `order_hk`, `part_hk`, `supplier_hk`, `linenumber INTEGER`; UNIQUE(`order_hk`,`linenumber`); FK на хабы и составной FK (`part_hk`,`supplier_hk`) → `lnk_part_supplier` |
| `dds.sat_region` | `parent_hk`, `hashdiff`, `name VARCHAR`, `comment VARCHAR` |
| `dds.sat_nation` | `parent_hk`, `hashdiff`, `name`, `comment` |
| `dds.sat_customer` | `parent_hk`, `hashdiff`, `name`, `address`, `phone`, `acctbal DECIMAL(18,2)`, `mktsegment`, `comment` |
| `dds.sat_supplier` | `parent_hk`, `hashdiff`, `name`, `address`, `phone`, `acctbal DECIMAL(18,2)`, `comment` |
| `dds.sat_part` | `parent_hk`, `hashdiff`, `name`, `mfgr`, `brand`, `type`, `size INTEGER`, `container`, `retailprice DECIMAL(18,2)`, `comment` |
| `dds.sat_partsupp` | `parent_hk`, `hashdiff`, `availqty INTEGER`, `supplycost DECIMAL(18,2)`, `comment`; родитель — `lnk_part_supplier` |
| `dds.sat_order` | `parent_hk`, `hashdiff`, `orderstatus`, `totalprice DECIMAL(18,2)`, `orderdate DATE`, `orderpriority`, `clerk`, `shippriority INTEGER`, `comment` |
| `dds.sat_lineitem` | `parent_hk`, `hashdiff`, `quantity DECIMAL(18,2)`, `extendedprice DECIMAL(18,2)`, `discount DECIMAL(18,2)`, `tax DECIMAL(18,2)`, `returnflag`, `linestatus`, `shipdate DATE`, `commitdate DATE`, `receiptdate DATE`, `shipinstruct`, `shipmode`, `comment`; родитель — `lnk_lineitem` |

Сателлиты: PK(`parent_hk`,`load_dts`), `hashdiff VARCHAR(64) NOT NULL`, FK `parent_hk` на одного родителя (хаб или линк). Все `VARCHAR` в DDS — без длины (D2: без усечения). М1: 61 поле источника распределено по 6 хабам/6 линкам/8 сателлитам; `field_map` в `tests/expected_schema.json` перечисляет все 61.

## 4. Staging (`stg`)

8 таблиц с колонками и типами источника (фиксируются `DESCRIBE tpch.tiny.*` на этапе 1): ключи — `BIGINT`/`INTEGER`, строки — `VARCHAR(n)` как в источнике, деньги/количество/ставки — `DOUBLE`, даты — `DATE`. PK логически не объявляются (физические PK только у DDS): дубли, NULL в ключах и нарушения ссылок ловят проверки входа, чтобы записать причину в `audit.rejects`. Проверки входа включают и конфликты с накопленной DDS: смена пары `(partkey,suppkey)` у существующего `(orderkey,linenumber)`, несовпадение BK↔`hk`, дубли; конфликт даёт строку в `rejects` и остановку до записи DDS. Порядок загрузки: `orders → lineitem → customer → partsupp → part → supplier → nation → region`.

## 5. Служебные таблицы

`stg.run_context(load_mode VARCHAR(4), batch_date DATE, load_dts TIMESTAMP(6) WITH TIME ZONE, run_id VARCHAR(36))` — ровно одна строка на пакет. `load_dts` монотонен: `GREATEST(current_timestamp(6), max(audit.run_events.event_dts)+1µs)`.

`audit.run_events(run_id, event VARCHAR(32), object_name VARCHAR(64), rows_read BIGINT, rows_inserted BIGINT, rows_rejected BIGINT, event_dts TIMESTAMP(6) WITH TIME ZONE, details VARCHAR, load_mode VARCHAR(4), batch_date DATE)`. События: `STARTED`, `RUN_CONTEXT_VALIDATED`, `STAGING_LOADED`, `STAGING_VALIDATED`, `DDS_HUBS_LOADED`, `DDS_LINKS_LOADED`, `DDS_SATELLITES_LOADED`, `VERIFIED`, `COMPLETED`, `FAILED` (пишет исполнитель при перехваченной ошибке).

`audit.rejects(run_id, stage VARCHAR(32), source_table VARCHAR(32), key_text VARCHAR(256), reason VARCHAR(128), detected_dts TIMESTAMP(6) WITH TIME ZONE)`.

## 6. Параметры запуска

Единственный редактируемый блок в `sql/20_batch/10_parameters.sql`:

```sql
TRUNCATE TABLE postgresql.stg.run_context;
INSERT INTO postgresql.stg.run_context (load_mode, batch_date, load_dts, run_id)
SELECT 'FULL', CAST(NULL AS DATE),
       GREATEST(current_timestamp(6),
                COALESCE((SELECT max(event_dts) FROM postgresql.audit.run_events), current_timestamp(6))
                + INTERVAL '0.000001' SECOND),
       CAST(uuid() AS varchar);
-- DAY: SELECT 'DAY', DATE '1995-03-15', ...
```

`sql/20_batch/20_validate_parameters.sql` проверяет ровно одну строку, `mode ∈ {FULL,DAY}` и пару `FULL+NULL` / `DAY+дата`; нарушение вызывает ошибку через guard `CAST(MIN(CASE WHEN ok THEN '1' ELSE 'INVALID RUN CONTEXT' END) AS BIGINT)`. Действия до DDS не выполняются. Неверная календарная дата (`DATE '1995-02-30'`) отвергается парсером. Тот же приём guard (`CAST(... AS BIGINT)` от aggregate-результата) используется для остановки при нарушении проверок staging и сверки: агрегат по таблице не сворачивается оптимизатором, поэтому ошибка возникает на исполнении.

## 7. JSON- и Python-типы

`tests/expected_schema.json`: `{version, snapshot, catalog, tables:[{schema,name,columns:[{name,type,nullable}],constraints:[{name,type,definition}]}], field_map:[{source,field,target}]}` — независимый эталон для D1 и генерации проверки схемы.

`tests/expected_profile.json`: `{generated_from, counts{}, sums{totalprice,extendedprice}, date_stats{min,max,distinct,top[],empty_candidate}, demo_dates[3], q9_baseline{rows,groups[]}}`.

`tests/expected_history.json`: `{versions:[1,2,2,3], profit_sequence:["60.00","56.00","56.00","60.00"], asof_run:2}`.

Python-dataclass: `ColumnSpec(name,type,nullable)`, `ConstraintSpec(name,type,definition)`, `TableSpec(schema,name,columns,constraints)`, `EntitySpec(kind,name,key_fields,descriptive_fields)`, `BuildConfig(mode,date,catalog,constraints,version,source)`, `TestResult(test_id,name,expected,actual,status,duration,samples)`, `Statement(text,ordinal,section)`.

Коды возврата всех исполнителей: `0` — все проверки PASS; `1` — расхождение результата; `2` — инфраструктурная ошибка (стенд недоступен, неполный прогон).

[Files]

Все пути ниже — от `module-2-final/`, кроме отмеченных «корень репозитория». Новые файлы создаются в ветке `release/1.0`.

## 1. Корень модуля

| Путь | Назначение |
|---|---|
| `README.md` | Быстрый старт, схема модели, соответствие критериям 2+2+2+2, инструкция DBeaver, ссылки на evidence и dist |
| `Makefile` | Цели `up wait down up-history wait-history probe profile model build run reset test-full test-day test-replay test-history test-mutations test-plans test-release test evidence release-check clean`; переменные `TRINO_URL`, `TRINO_PORT`, `POSTGRES_PORT`, `DAY`, `CONSTRAINTS` |
| `.env.example` | `TRINO_PORT=8080`, `TRINO_HISTORY_PORT=8081`, `POSTGRES_PORT=15432`, `POSTGRES_USER/PASSWORD/DB`, `TRINO_USER=guest`; без секретов |
| `.gitignore` | `.env`, `docs/tmp/`, `docs/evidence/raw/`, `build/`, `__pycache__/`, `.venv/`, `*.log`, `.DS_Store` |
| `VERSION` | `1.0.0` для шапки и отчётов |
| `dist/Бондарев_Петр_Итоговое_ДЗ_модуль_2_DDS_Data_Vault_Trino.sql` | Единственный сдаваемый файл (UTF-8, LF) |
| `dist/Бондарев_Петр_Итоговое_ДЗ_модуль_2_DDS_Data_Vault_Trino.sql.sha256` | Контрольная сумма собранного файла |

## 2. Docker-стенд

| Путь | Назначение |
|---|---|
| `docker/compose.yaml` | `name: module2-dds`; `postgres` (postgres:16.16-alpine, healthcheck `pg_isready`, volume `pgdata`, порт `${POSTGRES_PORT:-15432}`), `trino` (trinodb/trino:484, `${TRINO_PORT:-8080}:8080`, `docker/catalog/main`), `trino-history` (профиль `history`, `${TRINO_HISTORY_PORT:-8081}:8080`, `docker/catalog/history`), initdb |
| `docker/catalog/main/postgresql.properties` | `connector.name=postgresql`, `connection-url=jdbc:postgresql://postgres:5432/warehouse`, user/password, `insert.non-transactional-insert.enabled=false`, `postgresql.include-system-tables=true` |
| `docker/catalog/main/tpch.properties` | `connector.name=tpch`, `tpch.column-naming=SIMPLIFIED` |
| `docker/catalog/history/tpch.properties` | PostgreSQL-коннектор под именем `tpch` к БД `hist_source` (схема `tiny` — управляемый fixture) |
| `docker/catalog/history/postgresql.properties` | PostgreSQL-коннектор к БД `hist_target` (DDS для истории и сбоев) |
| `docker/initdb/10_databases.sh` | Создаёт `hist_source`, `hist_target` (идемпотентно); `warehouse` создаётся через `POSTGRES_DB` |

## 3. SQL-модули (сборка по `sql/build_order.txt`)

| Путь | Назначение |
|---|---|
| `sql/build_order.txt` | Явный порядок включения модулей; строка `@generated/verify_schema.sql` подставляется из `build/generated/` |
| `sql/00_preflight/10_environment.sql` | `SET TIME ZONE 'UTC'`, `SHOW CATALOGS`, версия Trino, наличие `tpch.tiny` и схем `postgresql.stg/dds/audit` |
| `sql/00_preflight/20_source_profile.sql` | `DESCRIBE` и `count(*)` восьми таблиц источника |
| `sql/10_ddl/10_schemas.sql` | `CREATE SCHEMA IF NOT EXISTS postgresql.stg`, `...dds`, `...audit` |
| `sql/10_ddl/20_run_log.sql` | `stg.run_context`, `audit.run_events`, `audit.rejects` |
| `sql/10_ddl/30_stg_tables.sql` | 8 staging-таблиц с исходными типами и `NOT NULL` |
| `sql/10_ddl/40_dds_hubs.sql` | 6 хабов (колонки, `NOT NULL`) |
| `sql/10_ddl/50_dds_links.sql` | 6 линков (колонки, `NOT NULL`) |
| `sql/10_ddl/60_dds_sats.sql` | 8 сателлитов (колонки, `NOT NULL`) |
| `sql/10_ddl/70_dds_constraints.sql` | PK/UNIQUE/FK через `CALL postgresql.system.execute(query => 'DO $$ ... $$')`; идемпотентно через `pg_constraint`; в режиме `logical` не включается |
| `build/generated/verify_schema.sql` | Генерируется `scripts/gen_verify_schema.py` из `tests/expected_schema.json`: сравнение `information_schema.columns` с эталоном и guard до DML |
| `sql/20_batch/10_parameters.sql` | Единственный блок FULL/DAY и даты |
| `sql/20_batch/20_validate_parameters.sql` | Guard пары режим/дата, ровно одной строки контекста и монотонности `load_dts`; событие `RUN_CONTEXT_VALIDATED` |
| `sql/20_batch/30_start_run.sql` | Событие `STARTED` с `run_id`, режимом и датой; выполняется после проверки параметров и до очистки staging |
| `sql/30_stage/10_clear_staging.sql` | `TRUNCATE` восьми staging-таблиц (только `stg`) |
| `sql/30_stage/20_load_orders.sql` … `27_load_region.sql` | Загрузка в порядке зависимостей; `(SELECT load_mode ...)='FULL' OR <связь с загруженным пакетом>`; `INSERT ... SELECT` с явными колонками |
| `sql/30_stage/28_audit_staging.sql` | `STAGING_LOADED` по каждой таблице |
| `sql/30_stage/30_validate_staging.sql` | NULL в ключах, дубли BK, коллизии `hk`, 10 ссылок TPC-H 1.4.2.3, диапазоны и round-trip `DOUBLE→DECIMAL(18,2)`, конфликты с накопленной DDS (смена пары у позиции, BK↔`hk`); нарушения в `audit.rejects`, затем guard |
| `sql/40_hubs/10_hub_region.sql` … `15_hub_order.sql` | Вставка отсутствующих хабов (`NOT EXISTS` по `hk`), `record_source='tpch.tiny.<таблица>'` |
| `sql/40_hubs/90_audit_hubs.sql` | `DDS_HUBS_LOADED`, `rows_inserted = count(dds.<hub> WHERE run_id = current)` |
| `sql/50_links/10_lnk_nation_region.sql` … `15_lnk_lineitem.sql` | Вставка отсутствующих линков, FK-хеши через имена родительских хабов |
| `sql/50_links/90_audit_links.sql` | `DDS_LINKS_LOADED` |
| `sql/60_sats/10_sat_region.sql` … `17_sat_lineitem.sql` | Первая версия или изменение относительно последней версии родителя (`row_number() ... order by load_dts desc`), один снимок на ключ в пакете |
| `sql/60_sats/90_audit_sats.sql` | `DDS_SATELLITES_LOADED` |
| `sql/70_checks/10_counts.sql` | Счётчики 20 таблиц DDS и 8 staging |
| `sql/70_checks/20_reconcile.sql` | Восстановление 8 отношений из DDS и сверка с источником `EXCEPT ALL` в обе стороны; ожидание: FULL, если есть успешный FULL или текущий режим FULL, иначе даты успешных DAY ∪ текущая дата; guard при расхождении |
| `sql/70_checks/40_constraints.sql` | Фактические PK/UNIQUE/FK из `postgresql.system.query(query => 'SELECT ... pg_constraint ...')` и соответствие модели по типу, набору колонок и цели (форматирование текста не сравнивается); в режиме `logical` файл заменяется сообщением о логическом режиме |
| `sql/70_checks/90_finalize.sql` | `VERIFIED`, `COMPLETED`, итоговая сводка `audit.run_events` |
| `sql/80_demo/10_profit_q9.sql` | Q9 по DDS и источнику, `EXCEPT ALL` обе стороны, вывод групп «страна поставщика, год» |
| `sql/80_demo/20_history_versions.sql` | Интервалы версий через `lead(load_dts)`; родители с >1 версией |
| `sql/80_demo/30_trace_lineitem.sql` | Одна позиция: заказ, деталь, поставщик, цена пары, даты, `run_id`/`load_dts` звеньев |

Раздел `sql/80_demo/` — только `SELECT`; он не меняет DDS и не является расширенным сценарием. Демонстрации сбоев, истории и намеренных ошибок (X2–X5) выполняются тестовым стендом и в сдаваемый файл не включаются.

## 4. Python-библиотеки и исполнители

| Путь | Назначение |
|---|---|
| `src/lib/env.py` | `load_env(path)` — KEY=VALUE из `.env`, значения по умолчанию |
| `src/lib/trino.py` | `TrinoClient`: REST `POST /v1/statement`, заголовки `X-Trino-User`, `X-Trino-Session: time_zone=UTC`, обработка `nextUri`, ошибок, `fetchall`, `scalar` |
| `src/lib/sqlsplit.py` | Разбор скрипта на statements: строки `'...'`, идентификаторы `"..."`, line/block-комментарии, `$$...$$` внутри строк; сохраняет секцию из последнего `-- ==== ... ====` маркера |
| `src/lib/psql.py` | `PsqlClient`: локальный `psql` при наличии, иначе `docker compose exec -T postgres psql`; `reset_schemas(db)`, `execute_file`, `scalar` |
| `src/wait_ready.py` | Опрос `/v1/info` до `starting=false` и `SELECT 1`; таймаут, код 2 |
| `src/probe_environment.py` | Проверки этапа 1: версия, каталоги, `system.execute/query`, `TRUNCATE`, `to_hex`/`sha256`, контрольный хеш, строковое представление `DECIMAL(18,2)`/`DATE` для hashdiff, типы `DESCRIBE`, точность времени; пишет `docs/evidence/environment.md` |
| `src/profile_tiny.py` | Профиль `tiny`: счётчики, суммы, даты (топ, пустая дата, границы года), Q9 baseline; пишет `tests/expected_profile.json` и `docs/evidence/profile_tiny.md`; предлагает 3 даты для демонстраций |
| `src/run_sql.py` | CLI: `--file`, `--trino-url`, `--mode`, `--date`, `--stop-after <ordinal>`, `--fail-after <ordinal>`; печатает статусы и время; при ошибке пишет `FAILED` в аудит и возвращает 1/2 |
| `src/reset_schemas.py` | Удаление `stg/dds/audit` в `warehouse` или `hist_target` (только тесты и release); защита `--yes` |
| `scripts/build_sql.py` | Сборка по `build_order.txt`, `BuildConfig`, шапка, маркеры секций, проверка запрещённых токенов, SHA-256, запись `.sha256`; режимы `--mode`, `--date`, `--catalog`, `--constraints`, `--out`, `--check` |
| `scripts/gen_verify_schema.py` | Генерация `build/generated/verify_schema.sql` из `tests/expected_schema.json` |
| `scripts/export_expected_schema.py` | Запись `tests/expected_schema.json` из `tests/model.py`; `--check` сравнивает с коммитом |
| `scripts/collect_evidence.py` | Read-only прогон контрольных запросов через Trino, сборка `docs/evidence/*.md` и протокола с `test_id`, режимом, датой, `run_id`, ожидаемым/фактическим, статусом, длительностью, ≤5 примерами |
| `scripts/make_model_diagram.py` | Управляемая SVG-компоновка ER-диаграммы: `docs/model.svg` и `docs/model.png` через `rsvg-convert`; при отсутствии `rsvg-convert` обновляет только SVG и печатает предупреждение |
| `scripts/check_release_file.py` | UTF-8/LF, наличие обязательных секций и параметра, отсутствие `psql/docker/localhost/password//Users/`, отсутствие `DROP SCHEMA dds`, SHA-256 |

## 5. Тесты и эталоны

| Путь | Назначение |
|---|---|
| `tests/model.py` | Единственный источник модели: `ColumnSpec/ConstraintSpec/TableSpec/EntitySpec`, 20 таблиц DDS + 8 staging + 3 audit, типы, ограничения, `field_map` на 61 поле; CLI `--write/--check` |
| `tests/expected_schema.json` | Коммитируемый эталон схемы (из `tests/model.py`) для D1 и генерации проверки |
| `tests/expected_profile.json` | Фактический профиль `tiny` (счётчики, суммы, даты, Q9 baseline) |
| `tests/expected_history.json` | Ожидаемые версии и прибыль X3 |
| `tests/hash_reference.py` | `enc`, `canon`, `hub_hk`, `link_hk`, `sat_hashdiff` на `hashlib`; независимая реализация M3 |
| `tests/reference.py` | Независимый эталон DAY: чтение источника через Trino, выбор заказов по датам, зависимости по ключам, `Counter` кортежей; Q9 по источнику |
| `tests/framework.py` | `Case`, `Report`: строки `test_id/name/expected/actual/status/duration/samples`, вывод Markdown+JSON, exit-code |
| `tests/run_tests.py` | CLI `--suite full|day|replay|history|mutations|plans|release|all`, `--date`, `--trino-url`, `--history-url`, `--keep`; сценарии, сводка, evidence |
| `tests/scenarios/common.py` | `ScenarioEnv`: reset схем, запуск собранного SQL (с параметрами), снимки 20 таблиц, хелперы сверки `EXCEPT ALL` |
| `tests/scenarios/test_m_model.py` | M1: 61 поле, восстановление 8 отношений, отсутствие чтения staging в обход DDS |
| `tests/scenarios/test_m_keys.py` | M2: уникальность ключей, FK, две одинаковые позиции, составная ссылка на `partsupp` |
| `tests/scenarios/test_m_hash.py` | M3: эталонные хеши, коды 0, роли чисел, NULL, пустая строка, разделитель, кириллица |
| `tests/scenarios/test_d_schema.py` | D1–D3: схема, повтор DDL, типы/точность, физические и логические ограничения |
| `tests/scenarios/test_f_full.py` | F1–F3: staging/FULL, отрицательные входы, сверка и суммы, повтор FULL |
| `tests/scenarios/test_j_day.py` | J1–J5: пустая БД, d1→d1→d2, пустой день, границы, ошибочные параметры, FULL↔DAY |
| `tests/scenarios/test_x_replay.py` | X1–X2: порядок/пропуск/повтор дней; обрыв после хабов, линков, в середине сателлитов; восстановление |
| `tests/scenarios/test_x_history.py` | X3–X4: 30→31→31→30, версии и прибыль, Q9 source↔DDS, трассировка позиции |
| `tests/scenarios/test_x_mutations.py` | X5: пять мутаций в изолированных копиях, ожидаемая проверка ловит каждую |
| `tests/scenarios/test_x_plans.py` | X6 (опционально): `EXPLAIN ANALYZE`, медиана 3 прогонов, `docs/evidence/plans/` |
| `tests/scenarios/test_p_release.py` | P1: два билда, SHA-256, чистый проект, оба режима, сравнение с модульным прогоном |
| `tests/fixtures/history_source.sql` | DDL `tiny.*` и контрольный набор из ACCEPTANCE §2 (region/nation/customer/supplier/part/partsupp/orders/lineitem) |
| `tests/fixtures/history_update_31.sql`, `history_update_30.sql` | Изменение `supplycost` пары (10,20) |
| `tests/fixtures/rejects_invalid_fk.sql`, `rejects_duplicate_pk.sql`, `rejects_wrong_pair.sql`, `rejects_null_key.sql` | Отрицательные входы F1/M3 |
| `tests/fixtures/mutations.py` | Текстовые мутации X5 и ожидаемые ID проверок |
| `tests/fixtures/make_identical_lines.sql` | Две одинаковые позиции заказа 100 (разные `linenumber`) |

## 6. Документация, свидетельства, CI

| Путь | Назначение |
|---|---|
| `docs/SPEC.md` | Обновление до 1.0: фактические типы, профиль, финальный блок параметров, ссылка на ER, подтверждение 61 поля |
| `docs/PLAN.md` | Обновление статуса этапов 1–7 после прогонов |
| `docs/model.svg`, `docs/model.png` | ER-диаграмма всех 20 таблиц с ключами и кардинальностями |
| `docs/evidence/README.md` | Индекс свидетельств и соответствие критериям |
| `docs/evidence/environment.md` | Версии, каталоги, проверка возможностей Trino |
| `docs/evidence/profile_tiny.md` | Профиль источника и выбранные даты |
| `docs/evidence/tests_report.md`, `tests_report.json` | Полный протокол испытаний по ACCEPTANCE §5 |
| `docs/evidence/protocol.md` | Сводный протокол сдачи: критерии, статусы, run_id, хеш файла |
| `docs/evidence/release_protocol.md` | Чистое окружение, оба режима, SHA-256 |
| `docs/evidence/plans/` | X6 (если выполнен); иначе пометка «отложено» |
| `.github/workflows/m2-dds.yml` | Корень репозитория: compose up, wait, build, test-release, test-full, test-day, evidence; артефакты даже при ошибке |

Изменяемые существующие файлы: `module-2-final/docs/SPEC.md`, `module-2-final/docs/PLAN.md` (статус), `module-2-final/docs/ACCEPTANCE.md` не меняется — результаты ведутся в evidence. Удаляемых и перемещаемых файлов нет; `module-2-final/docs/task/*` не трогать. Сам план — `implementation_plan.md` в корне репозитория (этот файл).

[Functions]

## 1. Python: библиотеки

| Функция | Файл | Назначение и контракт |
|---|---|---|
| `load_env(path=None) -> dict[str,str]` | `src/lib/env.py` | Читает KEY=VALUE, игнорирует комментарии; значения по умолчанию для портов/пользователей |
| `TrinoClient.__init__(url, user='guest', session=None)` | `src/lib/trino.py` | Базовая сессия `time_zone=UTC`, таймауты |
| `TrinoClient.execute(sql, fetch=True, timeout=600) -> TrinoResult` | `src/lib/trino.py` | POST `/v1/statement`, цикл `nextUri`, сбор колонок/строк/статистики, `TrinoError` с текстом сервера |
| `TrinoClient.execute_file(path, stop_after=None) -> list[StatementResult]` | `src/lib/trino.py` | Split + последовательное исполнение, номер/секция на каждый statement |
| `TrinoClient.scalar(sql) -> str`, `rows(sql) -> list[tuple]` | `src/lib/trino.py` | Утилиты для проверок |
| `TrinoClient.wait_ready(timeout=180) -> None` | `src/lib/trino.py` | Опрос `/v1/info`, затем `SELECT 1` |
| `split_statements(text) -> list[Statement]` | `src/lib/sqlsplit.py` | Корректно режет `;` вне строк/комментариев и `$$`-блоков; прикрепляет секцию |
| `PsqlClient.__init__(db='warehouse', project=None)` | `src/lib/psql.py` | Параметры из env; выбор локального `psql` или `docker compose exec` |
| `PsqlClient.psql(sql=None, file=None, tuples=True) -> CompletedProcess` | `src/lib/psql.py` | `ON_ERROR_STOP=1`, машинный вывод `-A -t` |
| `PsqlClient.reset_schemas(schemas=('stg','dds','audit'))` | `src/lib/psql.py` | `DROP SCHEMA IF EXISTS ... CASCADE` только в тестовой/релизной БД |
| `PsqlClient.seed(file, db)` | `src/lib/psql.py` | Заливка fixture в `hist_source` |
| `run(file, ...) -> int` | `src/run_sql.py` | Параметры `--mode/--date` подставляются только в блок параметров; `--stop-after`/`--fail-after` для X2; ошибка → `FAILED` в аудит |
| `probe() -> int` | `src/probe_environment.py` | Проверки стенда; пишет Markdown |
| `profile() -> int` | `src/profile_tiny.py` | Профиль, выбор дат, Q9 baseline; `--write` для JSON |
| `reset_cli() -> int` | `src/reset_schemas.py` | Обёртка с `--yes` |
| `main(argv) -> int` | `src/wait_ready.py` | Код 0/2 |

## 2. Python: сборка и свидетельства

| Функция | Файл | Назначение |
|---|---|---|
| `BuildConfig` + `parse_args()` | `scripts/build_sql.py` | Режим, дата, каталог, режим ограничений, версия, выход |
| `collect_parts(order_file, generated_dir) -> list[tuple[section,text]]` | `scripts/build_sql.py` | Читает порядок, подставляет `@generated/*` |
| `render_header(cfg) -> str` | `scripts/build_sql.py` | Версии, каталог, маршрут проверки, где менять режим/дату, модель, ограничения |
| `render_part(section, text) -> str` | `scripts/build_sql.py` | Маркеры `-- ==== section ====`, нормализация LF, финальный `;` |
| `guard_forbidden(text, cfg) -> list[str]` | `scripts/build_sql.py` | Запрещённые токены и опасные операции; при находке — exit 1 |
| `sha256_file(path) -> str`, `write_sha(path, digest)` | `scripts/build_sql.py` | Контрольная сумма и `.sha256` |
| `main(argv) -> int` | `scripts/build_sql.py` | `--check` пересобирает во временный файл и сравнивает SHA |
| `generate(expected_json, out) -> str` | `scripts/gen_verify_schema.py` | SQL: ожидаемые `(schema,table,column,type,nullable)` в `VALUES`, сравнение с `information_schema.columns`, guard |
| `export_model(check=False) -> int` | `scripts/export_expected_schema.py` | Пишет/сравнивает JSON из `tests/model.py` |
| `collect(out_dir) -> int` | `scripts/collect_evidence.py` | Выполняет контрольные SELECT, пишет протокол, не меняет DDS |
| `render_dot() -> str`, `main()` | `scripts/make_model_diagram.py` | Диаграмма 20 таблиц; рёбра PK→FK; кардинальности 1..1/1..N |
| `check(path) -> list[str]` | `scripts/check_release_file.py` | Проверки сдаваемого файла |

## 3. Python: тесты

| Функция | Файл | Назначение |
|---|---|---|
| `Case.run()` / `Report.add(result)` / `Report.write(paths)` | `tests/framework.py` | Единый формат результата, Markdown/JSON, итог и код возврата |
| `enc(v)`, `canon_decimal(v)`, `canon_date(v)` | `tests/hash_reference.py` | Независимое кодирование по M3 |
| `hub_hk(entity, values)`, `link_hk(entity, values)`, `sat_hashdiff(sat, fields)` | `tests/hash_reference.py` | SHA-256 через `hashlib`, нижний регистр hex |
| `load_source(trino) -> dict[str, list[dict]]` | `tests/reference.py` | Чтение 8 отношений источника (с канонизацией чисел) |
| `expected_relations(source, full=False, dates=None) -> dict[str, Counter]` | `tests/reference.py` | Независимый эталон: FULL или даты DAY + зависимости по ключам |
| `expected_q9(source, region='EUROPE', pattern='%green%') -> list[tuple]` | `tests/reference.py` | Эталон прибыли по стране поставщика и году |
| `ScenarioEnv.reset()`, `.run_release(mode, date)`, `.snapshot()`, `.diff(before, after)`, `.assert_same(...)` | `tests/scenarios/common.py` | Изоляция, запуск, снимки 20 таблиц |
| `test_m1(...)`, `test_m2(...)`, `test_m3(...)` … `test_p1(...)` | `tests/scenarios/*.py` | Возвращают `list[TestResult]`; каждый ID соответствует ACCEPTANCE |
| `main(argv) -> int` | `tests/run_tests.py` | Выбор suite, запуск, сводка, exit 0/1/2 |

Изменяемых и удаляемых функций нет: в `module-2-final` кода не было, все перечисленные функции создаются с нуля. Существующие функции `module-1-final` не затрагиваются.

[Classes]

Новые классы (все — Python, кроме SQL-сущностей; наследования нет, кроме `Exception`):

| Класс | Файл | Состав и роль |
|---|---|---|
| `TrinoClient` | `src/lib/trino.py` | Поля `url`, `user`, `session`, `timeout`; методы `execute`, `execute_file`, `scalar`, `rows`, `wait_ready`, `close`; единственная точка HTTP-общения с Trino |
| `TrinoError` | `src/lib/trino.py` | Наследник `Exception`: `message`, `error_code`, `sql`, `query_id`; отличает ошибку сервера от инфраструктурной |
| `TrinoResult` | `src/lib/trino.py` | Dataclass: `columns: list[str]`, `rows: list[tuple]`, `stats: dict`, `query_id` |
| `PsqlClient` | `src/lib/psql.py` | Поля `db`, `project`, `env`; методы `psql`, `scalar`, `rows`, `reset_schemas`, `seed`, `create_database` |
| `Statement` | `src/lib/sqlsplit.py` | Dataclass: `text`, `ordinal`, `section`, `start_line` |
| `BuildConfig` | `scripts/build_sql.py` | Dataclass: `mode`, `date`, `catalog`, `constraints`, `version`, `source`, `out`; валидирует пару mode/date |
| `ColumnSpec`, `ConstraintSpec`, `TableSpec`, `EntitySpec`, `Model` | `tests/model.py` | Описание 20 таблиц DDS + 8 staging + 3 audit, 61 поля (`field_map`), ограничений и правил хеширования; `Model.to_json()`, `Model.field_count()` |
| `TestResult` | `tests/framework.py` | Dataclass: `test_id`, `name`, `expected`, `actual`, `status`, `duration`, `samples`; сериализация в Markdown/JSON |
| `Case` | `tests/framework.py` | Обёртка одного сценария: `run(fn)`, перехват `TrinoError`/`AssertionError`, запись `FAILED` в аудит |
| `Report` | `tests/framework.py` | Накопление `TestResult`, группировка «обязательные / расширения», итог и exit-code |
| `ScenarioEnv` | `tests/scenarios/common.py` | Поля `trino`, `psql`, `cfg`, `workdir`; методы `reset`, `run_release`, `run_file`, `snapshot`, `diff`, `load_fixture` |

SQL-классы отсутствуют: Trino не хранит пользовательские функции/классы; повторяемые конструкции — CTE и guard-запросы. Изменяемых и удаляемых классов нет (в модуле не было кода).

[Dependencies]

Новые зависимости:
- Python 3.11+ (проверено на 3.14.5), только стандартная библиотека: `urllib.request`, `json`, `hashlib`, `decimal`, `dataclasses`, `subprocess`, `pathlib`, `unittest`-подобный собственный runner. Пакеты `trino`, `psycopg2`, `psycopg` не требуются (на машине отсутствуют).
- Docker 29+ и Docker Compose v2 (проверено: 29.9.3 / v5.7.0). Образы: `trinodb/trino:484` (тег существует; после этапа 1 зафиксировать digest в evidence) и `postgres:16.16-alpine` (тег существует; при необходимости `16.16`).
- GNU Make 3.81+, `curl` не обязателен (ожидание через Python). `psql` локально не обязателен: fallback — `docker compose exec`.
- Graphviz `dot` 16.1.0 для ER-диаграммы (опционально; committed SVG обязателен).
- Trino-возможности, подтверждённые документацией 484 и проверяемые на этапе 1: `sha256(varbinary)`, `to_hex(varbinary)`, `to_utf8`, `length(varbinary)`, `TRUNCATE` для PostgreSQL-коннектора, `CREATE SCHEMA/TABLE IF NOT EXISTS`, `CALL postgresql.system.execute(query => ...)`, `TABLE(postgresql.system.query(query => ...))`, `SET TIME ZONE`, `INSERT ... SELECT`, `EXECUTE IMMEDIATE` (не используется в основном пути, проверяется как резерв).
- PostgreSQL 16: `DO $$ ... $$`, `pg_constraint`, `timestamptz(6)`, `numeric(18,2)`.
- Ограничения: `CREATE TABLE` Trino поддерживает только `NOT NULL`; PK/UNIQUE/FK создаются нативными `ALTER TABLE` через `system.execute`. При недоступности процедуры сборка `--constraints logical` исключает эти блоки и оставляет логические проверки; в шапке и протоколе фиксируется режим.
- Проверяемое допущение: `INSERT INTO postgresql.dds.sat_x ... SELECT ... FROM postgresql.dds.sat_x` (чтение последней версии из той же таблицы) поддерживается PostgreSQL-коннектором; проверяется на этапе 1. Если Trino запрещает self-insert, последние версии материализуются в `stg.last_sat_*` перед вставкой без изменения контракта.
- Если `TRUNCATE` на стенде курса не поддержан, в сборке `--truncate=delete` staging и `run_context` очищаются `DELETE FROM`; результат и контракт не меняются, режим фиксируется в шапке.
- CI: GitHub Actions `ubuntu-latest`, Docker Compose, Python 3.12; workflow в корне репозитория. Секретов не требуется.
- Изменений версий существующих пакетов нет; `module-1-final` не затрагивается.

[Testing]

## 1. Принципы

Каждый тест получает независимый эталон и не использует код загрузчика для вычисления ожидания: M3 — Python `hashlib`; M1/F2/X4 — прямое чтение `tpch.tiny` и сравнение `EXCEPT ALL` в обе стороны (плюс Python `Counter` для DAY); D1 — `tests/expected_schema.json`; J/X2 — снимки 20 таблиц и журнал `audit`. Любой пропуск обязательного сценария, ошибка стенда или отсутствие результата дают не PASS. Тестовый стенд изолируется сбросом схем `stg/dds/audit` (или отдельным Compose-проектом), поэтому тесты не зависят от порядка запуска. Для истории используется отдельный Trino (`http://localhost:8081`), где `tpch.tiny` — PostgreSQL-схема с fixture: реальный `tpch.tiny` не изменяется.

Команды: `make test-full`, `make test-day DAY=...`, `make test-replay`, `make test-history`, `make test-mutations`, `make test-plans`, `make test-release`, `make test` (все, кроме X6), `make evidence`.

## 2. Обязательные критерии

| ID | Реализация проверки | Ожидание |
|---|---|---|
| M1 | `test_m_model`: `Model.field_count()==61`, `field_map` покрывает 8 отношений; восстановленные 8 запросов возвращают все поля; в SQL восстановления нет `stg` | Нет поля без пути; данные читаются только из DDS |
| M2 | `test_m_keys`: уникальность BK источника и `hk` DDS, anti-join по всем FK, составная проверка `(part_hk,supplier_hk)`; fixture с двумя одинаковыми позициями заказа 100 | Нарушений нет; две позиции дают два линка и две строки при восстановлении |
| M3 | `test_m_hash`: пересчёт всех `hk`/`hashdiff` из источника и fixture (`hashlib`), контрольный хеш заказа 100; fixture с кодами 0, одинаковыми числами в разных ролях, NULL в описательном поле, пустой строкой, `:`, кириллицей; отдельный запуск с NULL в ключе | Хеши совпали; разные ключи не схлопнулись; NULL в ключе отвергнут с причиной в `audit.rejects` |
| D1 | `test_d_schema`: сравнение `information_schema.columns` (Trino) с JSON для `stg/dds/audit`; ровно 20 base table в `dds`; повторный DDL с данными; предварительно созданная таблица с неверным типом | Имена/типы/обязательность совпадают; повтор не меняет данные; несовместимость остановлена до DML |
| D2 | `test_d_schema`: даты, `timestamptz(6)` с микросекундами, `DECIMAL(18,2)` (0.10, отрицательный `acctbal`), длинный комментарий; round-trip `DOUBLE→DECIMAL(18,2)→DOUBLE` с допуском `1e-9*max(1,|x|)` и диапазоном | Значения сохранены; несовместимый тип и потеря точности выявлены до загрузки |
| D3 | `test_d_schema`: список PK/UNIQUE/FK из `postgresql.system.query(...pg_constraint...)`; попытки вставить дубликат и осиротевшую ссылку; в `logical`-сборке — anti-join-проверки | В `physical` запись отвергнута PostgreSQL; в `logical` нарушение найдено тестом; режим указан в протоколе |
| F1 | `test_f_full`: staging FULL построчно и по суммам; негативные fixture `invalid_fk`, `duplicate_pk`, `wrong_pair` (ключи по отдельности есть, пары нет), `null_key`, конфликт смены пары у существующей позиции | На `tiny` все строки перенесены; в негативных опытах есть причина и ключ в `audit.rejects`, DDS не изменена |
| F2 | `test_f_full`: 8 отношений `EXCEPT ALL` обе стороны; клиенты без заказов; `sum(totalprice)`, `sum(extendedprice)`; число позиций | Обе разности пусты; суммы совпали; общая сумма заказа не умножена на число позиций |
| F3 | `test_f_full`: повтор FULL; снимок всех 20 таблиц до/после, включая `load_dts`, `run_id`, `record_source`; число строк по `run_id` | Ноль вставок и изменений; новый `COMPLETED` в журнале |
| J1 | `test_j_day`: пустая БД, `DAY(d1)`, дата с отгрузкой другого дня; эталон строится `tests/reference.py` по ключам (без хешей) | Только заказы D, все их позиции и точный набор зависимостей; обе позиции 100 видны при отгрузке d2 |
| J2 | `test_j_day`: последовательность d1, d1, d2 со снимком после каждого шага и накопленным эталоном | Повтор ничего не меняет; общие справочники в одном экземпляре; результат равен объединению дат |
| J3 | `test_j_day`: дата без заказов на пустой и заполненной БД; минимальная/максимальная дата профиля; переход года (fixture 31.12/01.01) | Пустой день — успешный нулевой пакет с `COMPLETED`; на границах нет пропусков и чужих заказов |
| J4 | `test_j_day`: `DAY + NULL`, `FULL + дата`, неизвестный режим, некалендарная дата | Ошибка до очистки staging и записи DDS; неявного перехода в FULL нет |
| J5 | `test_j_day`: FULL→DAY и DAY→FULL на отдельных чистых схемах | В первом случае DDS не меняется; во втором бизнес-данные и ключи совпадают с чистым FULL |
| X1 | `test_x_replay`: три непустые даты `tiny` (из профиля) прямым, обратным порядком, с пропуском и дозагрузкой, затем повтор; fixture — обе перестановки d1/d2 | После каждого успешного шага восстановление совпадает с независимым эталоном накопленных дат |
| X2 | `test_x_replay`: `run_sql --stop-after` после хабов, после линков и внутри сателлитов; проверка отсутствия `COMPLETED`; повтор дня; снимки | Прерванный запуск не помечен успешным; после повтора данные сходятся; ранее вставленные строки (включая `load_dts`/`run_id`) не заменены; в журнале видна цепочка восстановления |
| X3 | `test_x_history`: 4 FULL на fixture, цена пары (10,20) 30→31→31→30; проверка числа версий, прибыли GERMANY по Q9 и чтения на время второго запуска | Версий 1→2→2→3; прибыль 60.00→56.00→56.00→60.00; у пары (10,21) одна версия; as-of возвращает 31 |
| X4 | `test_x_history`: Q9 source↔DDS `EXCEPT ALL` + число строк до агрегации; трассировка одной позиции до `orderdate`, `supplycost`, `run_id` линка и сателлита | Группы «страна поставщика, год», суммы и строки совпали; FULL на `tiny` даёт непустой результат; трассировка полная |
| X5 | `test_x_mutations`: пять мутаций из ACCEPTANCE §4 (без `linenumber`; фильтр по `shipdate`; join `partsupp` по `partkey`; hashdiff по всей истории; исключение клиента без заказа); каждая — отдельная копия SQL | Каждый дефект ловится назначенной проверкой; базовый вариант проходит; сбой инфраструктуры не засчитывается |
| X6 | `test_x_plans` (опция): `EXPLAIN ANALYZE` чтения дня напрямую и из полной копии; прогрев; медиана 3 прогонов; `T_init` | Отражены объёмы входа/обмена и время; ускорение не является условием; при отказе — «отложено» |
| P1 | `test_p_release`: два запуска сборки в разные каталоги, сравнение SHA-256; запуск в отдельном Compose-проекте с чистой БД, FULL и DAY; сравнение с модульным прогоном | Сборки идентичны; файл не зависит от проекта; результаты совпали |
| P2 | `check_release_file` + инструкция: имя, шапка, отсутствие секретов/путей/очистки DDS; скачивание без авторизации проверяет пользователь | Скачан проверенный файл; хеш совпадает; ссылка доступна без входа |

## 3. Контрольный пример ACCEPTANCE §2

Fixture `tests/fixtures/history_source.sql` повторяет таблицу ожидаемых объёмов: DAY(d0) — 0 строк; DAY(d1) — region 1, nation 2, customer 1, supplier 1, part 1, partsupp 1, orders 1, lineitem 2, прибыль GERMANY 60.00; DAY(d2) — 1/1/1/1/1/1/1/1, прибыль FRANCE 5.00; d2,d1,d1 — 1/2/1/2/1/2/2/3 и обе прибыли; FULL — 2/3/2/2/1/2/2/3 и обе прибыли. Проверка «две одинаковые позиции» подтверждает раздельные ключи. Контроль ошибочного соединения: join `partsupp` только по `partkey` даёт 4 строки вместо 2 при той же сумме 60.00 — тест X4/X5 обязан сравнить число строк до агрегации.

## 4. Протокол и артефакты

`tests/run_tests.py` пишет `docs/evidence/tests_report.md` и `.json`; каждая строка содержит `test_id`, режим, дату, `run_id`, ожидаемое, фактическое, статус, длительность и ≤5 примеров расхождений. `scripts/collect_evidence.py` добавляет `protocol.md` (группировка 4 критериев отдельно от расширений, отложенные эксперименты не считаются успешными), `release_protocol.md` с SHA-256 и версиями, `plans/` для X6. Коды: 0 — все обязательные и заявленные расширенные проверки выполнены; 1 — расхождение; 2 — ошибка стенда или неполный прогон. Тесты не меняют `tpch.tiny` и не удаляют строки DDS, кроме полного сброса схем в тестовой БД.

[Implementation Order]

Работы выполняются в `module-2-final/` на ветке `release/1.0`. После каждого этапа фиксируется свидетельство в `docs/evidence/`; коммиты и отправка — по команде пользователя, слияние в `dev` и `main` — отдельными командами.

1. **Подготовка репозитория и стенда.** Создать `.gitignore`, `.env.example`, `VERSION`, `README.md` (каркас), `docker/compose.yaml`, каталоги `docker/catalog/main|history`, `docker/initdb/10_databases.sh`. Запустить `make up wait`; убедиться, что `SELECT 1` через Trino работает, PostgreSQL доступен, TPC-H каталог виден.
   Ворота: `SHOW CATALOGS` содержит `tpch` и `postgresql`; `SELECT count(*) FROM tpch.tiny.region` = 5.

2. **Проба возможностей и профиль источника.** Написать `src/lib/env.py`, `src/lib/trino.py`, `src/lib/sqlsplit.py`, `src/wait_ready.py`, `src/probe_environment.py`; выполнить проверки `system.execute`, `system.query`, `TRUNCATE`, `to_hex(sha256(...))`, контрольный хеш M3, `current_timestamp(6)`, `DESCRIBE` восьми таблиц. Зафиксировать версии и digest образов в `docs/evidence/environment.md`.
   Ворота: запись из Trino видна в PostgreSQL; хеш совпал с `b34a9f8...`; создание и удаление тестовой таблицы с FK через `system.execute` проходит.

3. **Модель и спецификация 1.0.** Написать `tests/model.py` (20 таблиц, 61 поле, ограничения), `scripts/export_expected_schema.py`, сгенерировать `tests/expected_schema.json`; `src/profile_tiny.py` → `tests/expected_profile.json` и `docs/evidence/profile_tiny.md`; выбрать 3 непустые даты, пустую дату и проверить непустой Q9 (`green`, `EUROPE`). Сгенерировать `docs/model.svg`/`docs/model.png`; обновить `docs/SPEC.md` до 1.0 (фактические типы, параметры, ссылка на ER).
   Ворота: `field_count()==61`; JSON содержит 20 таблиц DDS + 8 staging + 3 audit; `Expected_profile` совпадает с живым источником; диаграмма содержит 20 таблиц.

4. **DDL, параметры и staging.** Реализовать `sql/00_preflight`, `sql/10_ddl/10..60`, `sql/20_batch`, `sql/30_stage/10..28`, генератор `scripts/gen_verify_schema.py` и `build/generated/verify_schema.sql`, `sql/10_ddl/70_dds_constraints.sql`. Собрать первый файл `make build` (FULL) и выполнить на чистой БД; проверить D1/D2: 20 таблиц, типы, повторный DDL.
   Ворота: `make build` без запрещённых токенов; `SELECT count(*)` по `information_schema` = 20 base table в `dds`; повторный запуск DDL не меняет данные; guard ловит заранее созданную несовместимую таблицу.

5. **Проверки входа.** Написать `sql/30_stage/30_validate_staging.sql`: NULL/дубли/коллизии, 10 ссылок TPC-H, диапазоны и round-trip чисел; негативные fixture. Проверить, что при ошибке DDS не меняется, а `audit.rejects` содержит ключ и причину.
   Ворота: `F1` на `tiny` — все строки; на каждом негативном fixture — отказ и запись в rejects.

6. **Загрузка DDS.** Реализовать хабы, линки, сателлиты, аудит этапов, `sql/70_checks/10_counts.sql` и `20_reconcile.sql`, `90_finalize.sql`. Выполнить FULL дважды на `tiny`.
   Ворота: M1–M3, F2–F3 PASS; обе разности `EXCEPT ALL` пусты; суммы совпали; повтор — ноль вставок и новый `COMPLETED`.

7. **DAY и переключение режимов.** Проверить, что staging-условия работают для DAY без изменения остальных модулей; реализовать `tests/scenarios/test_j_day.py` и `tests/reference.py`; проверить J1–J5 на собранном файле через `make test-day DAY=...`, включая пустой день, ошибочные параметры и FULL↔DAY.
   Ворота: J1–J5 PASS; при изменении только блока параметров файл переходит между FULL и DAY; J4 завершает работу до DML.

8. **Сборочный конвейер и проверки файла.** Дописать `scripts/build_sql.py` (шапка, маркеры, `--check`, SHA-256), `scripts/check_release_file.py`, `scripts/collect_evidence.py`. Проверить повторяемость: две сборки в разные каталоги дают одинаковый SHA-256; смена режима меняет только блок параметров.
   Ворота: P1 (сборка) PASS; файл UTF-8/LF; запрещённых токенов нет; `docs/evidence/protocol.md` формируется.

9. **Каркас тестов и обязательные сценарии.** Реализовать `tests/framework.py`, `tests/scenarios/common.py`, `test_m_*`, `test_d_schema.py`, `test_f_full.py`, `test_j_day.py`; `tests/run_tests.py` с suite `full|day|all`. Прогон на чистом стенде.
   Ворота: все обязательные тесты PASS; отчёт содержит `expected/actual/status/duration`; exit-code 0; повторный прогон даёт тот же результат.

10. **Расширения X1–X5.** Поднять `trino-history`, залить `history_source.sql`; реализовать `test_x_replay.py` (X1–X2), `test_x_history.py` (X3–X4), `test_x_mutations.py` (X5). X6 — только при наличии времени, отдельной целью `make test-plans` с пометкой в протоколе.
    Ворота: X1–X5 PASS; версии 1→2→2→3 и прибыль 60→56→56→60; каждая мутация поймана своей проверкой; прерванный запуск не имеет `COMPLETED`, после повтора данные сходятся.

11. **Репетиция сдачи.** `make test-release`: отдельный Compose-проект (`-p module2-release`, порты 8082/15433), чистая БД, запуск именно `dist/…sql` для FULL и DAY, сверка с модульным прогоном, фиксация SHA-256 в `docs/evidence/release_protocol.md`. Проверить инструкцию DBeaver (Trino, `localhost:8080`, `guest`, без БД/схемы, выполнение скрипта с остановкой при ошибке).
    Ворота: P1 PASS; оба режима воспроизведены; хеш совпадает; отчёт содержит версии и `run_id`.

12. **Документация, CI и завершение.** Обновить `README.md` (критерии, модель, команды, DBeaver, evidence), `docs/PLAN.md` (статус), `docs/evidence/README.md`; добавить `.github/workflows/m2-dds.yml` (compose up, wait, build, test-release, test-full, test-day, evidence, artifacts `always()`). Проверить `.gitignore` (нет `.env`, `docs/tmp`, `build`, `evidence/raw`). Коммиты и push — по команде; затем по отдельной команде слияние в `dev`, потом `main`.

**Определение готовности (Definition of Done):** обязательные M1–M3, D1–D3, F1–F3, J1–J5 и заявленные X1–X5 имеют статус PASS в `docs/evidence/tests_report.md`; собранный файл проходит `make test-release` в чистом окружении; SHA-256 зафиксирован; README позволяет преподавателю открыть файл в DBeaver и повторить оба режима без доступа к репозиторию; все изменения находятся в `release/1.0` и не затрагивают `module-1-final`.

**Порядок минимизирует конфликты:** сначала стенд и профиль (без них нельзя зафиксировать типы), затем модель/JSON/DDL, затем staging и проверки входа, только после них DDS и сверка; DAY использует уже проверенный путь записи, расширения — уже собранный файл; release и CI — последними, когда команды Makefile стабильны.
