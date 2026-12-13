# Протокол испытаний

| ID | Проверка | Ожидаемое | Фактическое | Статус | Сек. |
|---|---|---|---|---|---|
| D3 | дубликат PK отвергнут PostgreSQL | True | True | PASS | 0.00 |
| D3 | осиротевшая ссылка отвергнута PostgreSQL | True | True | PASS | 0.00 |
| M3 | NULL в ключе отвергается эталоном | True | True | PASS | 0.00 |
| F1 | негативный вход rejects_invalid_fk.sql отвергнут с причиной | True | True | PASS | 0.00 |
|  | пример расхождения |  | ('orderkey not in orders',) |  |  |
| F1 | негативный вход rejects_duplicate_pk.sql отвергнут с причиной | True | True | PASS | 0.00 |
|  | пример расхождения |  | ('duplicate business key',) |  |  |
|  | пример расхождения |  | ('hash collision',) |  |  |
| F1 | негативный вход rejects_wrong_pair.sql отвергнут с причиной | True | True | PASS | 0.00 |
|  | пример расхождения |  | ('partkey,suppkey not in partsupp',) |  |  |

Итого: 6, провалено: 0
