# Протокол испытаний

| ID | Проверка | Ожидаемое | Фактическое | Статус | Сек. |
|---|---|---|---|---|---|
| P1 | две сборки совпадают по SHA-256 | e510503d2e506d2ab452f5a1e7316f7ec124b1558684081f09a64252dcbba0d3 | e510503d2e506d2ab452f5a1e7316f7ec124b1558684081f09a64252dcbba0d3 | PASS | 0.00 |
| P1 | FULL в чистом проекте: staging | {'region': 5, 'nation': 25, 'customer': 1500, 'supplier': 100, 'part': 2000, 'partsupp': 8000, 'orders': 15000, 'lineitem': 60175} | {'region': 5, 'nation': 25, 'customer': 1500, 'supplier': 100, 'part': 2000, 'partsupp': 8000, 'orders': 15000, 'lineitem': 60175} | PASS | 0.00 |
| P1 | FULL в чистом проекте: сверка | {'region': 0, 'nation': 0, 'customer': 0, 'supplier': 0, 'part': 0, 'partsupp': 0, 'orders': 0, 'lineitem': 0} | {'region': 0, 'nation': 0, 'customer': 0, 'supplier': 0, 'part': 0, 'partsupp': 0, 'orders': 0, 'lineitem': 0} | PASS | 0.00 |
| P1 | DAY в чистом проекте: отношения | {'customer': 16, 'lineitem': 67, 'nation': 25, 'orders': 16, 'part': 66, 'partsupp': 66, 'region': 5, 'supplier': 48} | {'nation': 25, 'region': 5, 'lineitem': 67, 'partsupp': 66, 'customer': 16, 'orders': 16, 'part': 66, 'supplier': 48} | PASS | 0.00 |
| P1 | протокол релиза записан | True | True | PASS | 0.00 |

Итого: 5, провалено: 0
