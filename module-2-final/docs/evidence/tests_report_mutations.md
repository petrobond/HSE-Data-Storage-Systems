# Протокол испытаний

| ID | Проверка | Ожидаемое | Фактическое | Статус | Сек. |
|---|---|---|---|---|---|
| X5 | частичное соединение partsupp ломает Q9 | True | True | PASS | 0.00 |
| X5 | мутация lineitem_hash_without_linenumber обнаружена (M3) | True | True | PASS | 0.00 |
| X5 | мутация lineitem_filter_by_shipdate обнаружена (J1) | True | True | PASS | 0.00 |
| X5 | мутация exclude_customer_without_orders обнаружена (F2) | True | True | PASS | 0.00 |

Итого: 4, провалено: 0
