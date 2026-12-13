# Протокол испытаний

| ID | Проверка | Ожидаемое | Фактическое | Статус | Сек. |
|---|---|---|---|---|---|
| D1 | схема stg/dds/audit совпадает с expected_schema.json | (238, 0, 0) | (238, 0, 0) | PASS | 0.00 |
|  | пример расхождения |  | missing=[] |  |  |
|  | пример расхождения |  | extra=[] |  |  |
| D1 | в dds ровно 20 base table | 20 | 20 | PASS | 0.00 |
| F1 | staging FULL совпадает со счётчиками профиля | {'region': 5, 'nation': 25, 'customer': 1500, 'supplier': 100, 'part': 2000, 'partsupp': 8000, 'orders': 15000, 'lineitem': 60175} | {'region': 5, 'nation': 25, 'customer': 1500, 'supplier': 100, 'part': 2000, 'partsupp': 8000, 'orders': 15000, 'lineitem': 60175} | PASS | 0.00 |
| F1 | нет отклонённых строк на tiny | 0 | 0 | PASS | 0.00 |
| F2 | восстановленные отношения совпадают по числу строк | {'customer': 1500, 'lineitem': 60175, 'nation': 25, 'orders': 15000, 'part': 2000, 'partsupp': 8000, 'region': 5, 'supplier': 100} | {'region': 5, 'nation': 25, 'customer': 1500, 'supplier': 100, 'part': 2000, 'partsupp': 8000, 'orders': 15000, 'lineitem': 60175} | PASS | 0.00 |
| F2 | суммы totalprice/extendedprice совпадают | {'totalprice': '2127396830.02', 'extendedprice': '2152189760.47'} | {'totalprice': '2127396830.02', 'extendedprice': '2152189760.47'} | PASS | 0.00 |
| F2 | клиенты без заказов присутствуют в DDS | 500 | 500 | PASS | 0.00 |
| F2 | audit.reconcile_result: все отношения без расхождений | {'customer': 0, 'lineitem': 0, 'nation': 0, 'orders': 0, 'part': 0, 'partsupp': 0, 'region': 0, 'supplier': 0} | {'customer': 0, 'lineitem': 0, 'nation': 0, 'orders': 0, 'part': 0, 'partsupp': 0, 'region': 0, 'supplier': 0} | PASS | 0.00 |
| M1 | field_map покрывает 61 исходное поле | 61 | 61 | PASS | 0.00 |
| M1 | field_map ссылается только на 8 отношений источника | 0 | 0 | PASS | 0.00 |
| D3 | число физических ограничений dds | 54 | 54 | PASS | 0.00 |
| D2 | тип денежной суммы | decimal(18,2) | decimal(18,2) | PASS | 0.00 |
| D2 | тип времени наблюдения | timestamp(6) with time zone | timestamp(6) with time zone | PASS | 0.00 |
| M3 | hk всех хабов совпадают с hashlib | 0 | 0 | PASS | 0.00 |
| M3 | hk lnk_lineitem совпадают с hashlib | 0 | 0 | PASS | 0.00 |
| M3 | hashdiff всех сателлитов совпадают с hashlib | 0 | 0 | PASS | 0.00 |
| M2 | каждая позиция ссылается на существующую пару part_supplier | 0 | 0 | PASS | 0.00 |
| M2 | нет совпавших hk у разных ключей | 0 | 0 | PASS | 0.00 |
| D3 | режим ограничений physical зафиксирован | physical | physical | PASS | 0.00 |
| F3 | повтор FULL не изменил число строк | {'stg.region': 5, 'stg.nation': 25, 'stg.customer': 1500, 'stg.supplier': 100, 'stg.part': 2000, 'stg.partsupp': 8000, 'stg.orders': 15000, 'stg.lineitem': 60175, 'dds.hub_region': 5, 'dds.hub_nation': 25, 'dds.hub_customer': 1500, 'dds.hub_supplier': 100, 'dds.hub_part': 2000, 'dds.hub_order': 15000, 'dds.lnk_nation_region': 25, 'dds.lnk_customer_nation': 1500, 'dds.lnk_supplier_nation': 100, 'dds.lnk_order_customer': 15000, 'dds.lnk_part_supplier': 8000, 'dds.lnk_lineitem': 60175, 'dds.sat_region': 5, 'dds.sat_nation': 25, 'dds.sat_customer': 1500, 'dds.sat_supplier': 100, 'dds.sat_part': 2000, 'dds.sat_partsupp': 8000, 'dds.sat_order': 15000, 'dds.sat_lineitem': 60175} | {'stg.region': 5, 'stg.nation': 25, 'stg.customer': 1500, 'stg.supplier': 100, 'stg.part': 2000, 'stg.partsupp': 8000, 'stg.orders': 15000, 'stg.lineitem': 60175, 'dds.hub_region': 5, 'dds.hub_nation': 25, 'dds.hub_customer': 1500, 'dds.hub_supplier': 100, 'dds.hub_part': 2000, 'dds.hub_order': 15000, 'dds.lnk_nation_region': 25, 'dds.lnk_customer_nation': 1500, 'dds.lnk_supplier_nation': 100, 'dds.lnk_order_customer': 15000, 'dds.lnk_part_supplier': 8000, 'dds.lnk_lineitem': 60175, 'dds.sat_region': 5, 'dds.sat_nation': 25, 'dds.sat_customer': 1500, 'dds.sat_supplier': 100, 'dds.sat_part': 2000, 'dds.sat_partsupp': 8000, 'dds.sat_order': 15000, 'dds.sat_lineitem': 60175} | PASS | 0.00 |
| F3 | повтор FULL не вставил строк | 0 | 0 | PASS | 0.00 |
| F3 | новый запуск отмечен COMPLETED | 1 | 1 | PASS | 0.00 |

Итого: 22, провалено: 0
