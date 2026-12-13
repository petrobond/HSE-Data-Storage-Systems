# Протокол испытаний

| ID | Проверка | Ожидаемое | Фактическое | Статус | Сек. |
|---|---|---|---|---|---|
| J1 | DAY(d1) завершён | 1 | 1 | PASS | 0.00 |
| J1 | DAY(d1) отношения и зависимости | {'customer': 16, 'lineitem': 67, 'nation': 25, 'orders': 16, 'part': 66, 'partsupp': 66, 'region': 5, 'supplier': 48} | {'region': 5, 'nation': 25, 'customer': 16, 'supplier': 48, 'part': 66, 'partsupp': 66, 'orders': 16, 'lineitem': 67} | PASS | 0.00 |
| J1 | DAY(d1) суммы | {'totalprice': '2302515.01', 'extendedprice': '2323157.13'} | {'totalprice': '2302515.01', 'extendedprice': '2323157.13'} | PASS | 0.00 |
| J2 | повтор DAY(d1) не меняет счётчики | {'region': 5, 'nation': 25, 'customer': 16, 'supplier': 48, 'part': 66, 'partsupp': 66, 'orders': 16, 'lineitem': 67} | {'region': 5, 'nation': 25, 'customer': 16, 'supplier': 48, 'part': 66, 'partsupp': 66, 'orders': 16, 'lineitem': 67} | PASS | 0.00 |
| J2 | повтор DAY(d1) завершён | 1 | 1 | PASS | 0.00 |
| J2 | повтор не вставил строк в hub_order/lnk_lineitem/sat_lineitem | 0 | 0 | PASS | 0.00 |
| J2 | после d1,d1,d2 отношения совпадают с эталоном | {'customer': 32, 'lineitem': 127, 'nation': 25, 'orders': 32, 'part': 120, 'partsupp': 125, 'region': 5, 'supplier': 71} | {'region': 5, 'nation': 25, 'customer': 32, 'supplier': 71, 'part': 120, 'partsupp': 125, 'orders': 32, 'lineitem': 127} | PASS | 0.00 |
| J2 | reconcile после двух дней | {'customer': 0, 'lineitem': 0, 'nation': 0, 'orders': 0, 'part': 0, 'partsupp': 0, 'region': 0, 'supplier': 0} | {'customer': 0, 'lineitem': 0, 'nation': 0, 'orders': 0, 'part': 0, 'partsupp': 0, 'region': 0, 'supplier': 0} | PASS | 0.00 |
| J3 | пустой день завершён | 1 | 1 | PASS | 0.00 |
| J3 | пустой день не изменил DDS | {'region': 5, 'nation': 25, 'customer': 32, 'supplier': 71, 'part': 120, 'partsupp': 125, 'orders': 32, 'lineitem': 127} | {'region': 5, 'nation': 25, 'customer': 32, 'supplier': 71, 'part': 120, 'partsupp': 125, 'orders': 32, 'lineitem': 127} | PASS | 0.00 |
| J4 | DAY без даты отвергнут до DML | 1 | 1 | PASS | 0.00 |
| J5 | DAY→FULL совпадает с полным эталоном | {'customer': 1500, 'lineitem': 60175, 'nation': 25, 'orders': 15000, 'part': 2000, 'partsupp': 8000, 'region': 5, 'supplier': 100} | {'region': 5, 'nation': 25, 'customer': 1500, 'supplier': 100, 'part': 2000, 'partsupp': 8000, 'orders': 15000, 'lineitem': 60175} | PASS | 0.00 |
| J5 | FULL→DAY не меняет полную DDS | {'customer': 1500, 'lineitem': 60175, 'nation': 25, 'orders': 15000, 'part': 2000, 'partsupp': 8000, 'region': 5, 'supplier': 100} | {'region': 5, 'nation': 25, 'customer': 1500, 'supplier': 100, 'part': 2000, 'partsupp': 8000, 'orders': 15000, 'lineitem': 60175} | PASS | 0.00 |
| J5 | накопленные DAY-данные после FULL остаются полными | {'customer': 1500, 'lineitem': 60175, 'nation': 25, 'orders': 15000, 'part': 2000, 'partsupp': 8000, 'region': 5, 'supplier': 100} | {'region': 5, 'nation': 25, 'customer': 1500, 'supplier': 100, 'part': 2000, 'partsupp': 8000, 'orders': 15000, 'lineitem': 60175} | PASS | 0.00 |

Итого: 14, провалено: 0
