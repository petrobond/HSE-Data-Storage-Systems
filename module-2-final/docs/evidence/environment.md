# Проверка стенда

Trino: `http://localhost:8080`
PostgreSQL: `localhost:15432`

| Проверка | Статус | Фактический результат |
|---|---|---|
| Версия Trino | PASS | _col0<br>484 |
| Каталоги | PASS | Catalog<br>postgresql; system; tpch |
| TPC-H tiny region | PASS | regions<br>5 |
| Контрольный хеш M3 | PASS | hk<br>b34a9f8aa6b9e2ad25c42c3afcdf39013a7a329e5cfc4bc22e99f39b89a28393 |
| Длина UTF-8 (кириллица) | PASS | bytes \| chars<br>12 \| 6 |
| Точность времени | PASS | ts \| txt<br>2026-12-13 15:41:08.208 UTC \| 2026-12-13 15:41:08.208164 UTC |
| GREATEST и интервал | PASS | ts<br>2026-12-13 15:41:08.233 UTC |
| DECIMAL как строка | PASS | txt \| dec<br>100.00 \| 0.10 |
| DATE как строка | PASS | txt<br>1995-03-15 |
| TRUNCATE | PASS | OK |
| probe table | PASS | OK |
| system.execute + DO + PK | PASS | metric_name \| metric_value<br> |
| system.query | PASS | x<br>1 |
| insert probe | PASS | rows<br>1 |
| truncate probe | PASS | OK |
| drop probe | PASS | OK |
| drop probe schema | PASS | OK |
| Самочтение целевой таблицы | PASS | _col0<br>148 |

## Образы

- `trinodb/trino:484`: `sha256:0d22d9d4333a49dbb3194118d9a14e6726ed90f7eb76afdfe883df90a8b6ece1`
- `postgres:16.16-alpine`: `sha256:38fc304aa5b136f221507ef048367b45c83eb46f171b72bb944de128966a79d6`
