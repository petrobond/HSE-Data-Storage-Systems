# Модуль 2. DDS/Data Vault на Trino и PostgreSQL

Итоговое домашнее задание: слой DDS по методологии Data Vault для TPC-H `tiny`.
Источник — `tpch.tiny`, хранение — PostgreSQL, все чтения источника и записи DDS
выполняются через Trino. Сдаваемый результат — один SQL-файл:

```
dist/Бондарев_Петр_Итоговое_ДЗ_модуль_2_DDS_Data_Vault_Trino.sql
```

В файле есть DDL, полная загрузка, выбор FULL/DAY, проверки восстановления,
Q9, история версий и трассировка одной позиции. Репозиторий нужен для
воспроизводимой сборки, тестов и протокола.

## Модель

| Слой | Состав |
|---|---|
| Хабы (6) | `hub_region`, `hub_nation`, `hub_customer`, `hub_supplier`, `hub_part`, `hub_order` |
| Линки (6) | `lnk_nation_region`, `lnk_customer_nation`, `lnk_supplier_nation`, `lnk_order_customer`, `lnk_part_supplier`, `lnk_lineitem` |
| Сателлиты (8) | `sat_region`, `sat_nation`, `sat_customer`, `sat_supplier`, `sat_part`, `sat_partsupp`, `sat_order`, `sat_lineitem` |

61 исходное поле восстанавливается из хабов, линков и последних версий
сателлитов без чтения staging. Ключ `hk` — `sha256` от кодированных значений,
`hashdiff` — версия атрибутов сателлита. Схема: [docs/model.svg](docs/model.svg).
Для пересборки PNG из SVG нужен `rsvg-convert` (пакет librsvg); без него
`make model` обновляет только SVG.

## Быстрый старт

```bash
cp .env.example .env
make up wait
make profile            # профиль tpch.tiny и tests/expected_profile.json
make build              # сборка dist/ и SHA-256
make test-full          # M/D/F + повтор FULL
make test-day DAY=1995-09-16
make test-replay        # X1–X2
make test-history       # X3–X4, поднимает trino-history
make test-mutations     # X5
make evidence           # протокол в docs/evidence/
```

`make test-release` поднимает отдельный Compose-проект (`module2-release`,
порты 8082/15433), запускает именно собранный файл и удаляет контейнеры.

## Параметры

В сдаваемом файле один блок:

```sql
SELECT 'FULL', CAST(NULL AS DATE)
```

Для загрузки дня замените его на:

```sql
SELECT 'DAY', DATE '1995-09-16'
```

и выполните скрипт целиком с остановкой при ошибке. Время наблюдения пакета
фиксируется один раз в UTC; дата заказа и `shipdate`/`commitdate`/`receiptdate`
не подменяют это время.

## DBeaver

Подключение: драйвер Trino, хост `localhost`, порт `8080`, пользователь `guest`,
БД и схема не заполняются, пароль пустой. Откройте SQL-файл и выполните как
скрипт с остановкой при первой ошибке. Если каталог PostgreSQL называется иначе,
пересоберите файл: `python3 scripts/build_sql.py --catalog <имя>`.

## Проверки

Обязательные сценарии M1–M3, D1–D3, F1–F3, J1–J5 и расширения X1–X5
описаны в [docs/ACCEPTANCE.md](docs/ACCEPTANCE.md). Сводка прогона:
[docs/evidence/tests_report_summary.md](docs/evidence/tests_report_summary.md),
полный протокол FULL:
[docs/evidence/tests_report_full.md](docs/evidence/tests_report_full.md),
события и Q9 последнего запуска:
[docs/evidence/protocol.md](docs/evidence/protocol.md).

Быстрые команды:

```bash
make test-full          # схема, ключи, хеши, сверка, суммы, повтор FULL
make test-day DAY=...   # пустая БД, повтор, соседние даты, пустой день, ошибки
make test-replay        # порядок дней, пропуск, обрыв и восстановление
make test-history       # 30→31→31→30, версии и прибыль 60→56→56→60
make test-mutations     # намеренные ошибки X5
make release-check      # UTF-8/LF, запрещённые токены, SHA-256
```

Результат прогона 13.12.2026: **83 проверки, 0 провалов** (FULL 22, DAY 14,
история 14, повтор/сбои 18, мутации 4, негативные входы 6, релиз 5).
Сводка — `docs/evidence/tests_report_summary.md`.


## Ограничения

- Один процесс записи на схему; `daemon`/параллельная загрузка не поддерживаются.
- `system.execute` используется для физических PK/UNIQUE/FK. Если стенд курса
  запрещает процедуру, соберите `python3 scripts/build_sql.py --constraints logical`;
  в шапке и протоколе будет указан логический режим.
- `tpch.tiny` статичен; история демонстрируется на fixture в отдельном
  `trino-history` (`tpch.tiny` = PostgreSQL-схема `tiny`), реальные данные не меняются.
- X6 (план выполнения) отложен и не входит в критерий успеха.

## Структура

```
docker/             Trino 484 + PostgreSQL 16, каталоги main/history
sql/                модули: preflight, DDL, batch, staging, hubs, links, sats, checks, demo
src/                клиент Trino REST, psql, профиль, запуск SQL
scripts/            сборка, генерация проверки схемы, ER, протокол
tests/              независимые эталоны, fixtures, сценарии M/D/F/J/X
docs/               SPEC, PLAN, ACCEPTANCE, model.svg, evidence
dist/               единственный файл сдачи и его SHA-256
```

CI: `.github/workflows/m2-dds.yml` в корне репозитория. Секреты не требуются.
