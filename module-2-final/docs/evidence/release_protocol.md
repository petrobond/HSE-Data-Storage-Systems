# Релизная проверка

- SHA-256 сборки: `e510503d2e506d2ab452f5a1e7316f7ec124b1558684081f09a64252dcbba0d3`
- Trino: 484, PostgreSQL: 16.16
- FULL staging: `{'region': 5, 'nation': 25, 'customer': 1500, 'supplier': 100, 'part': 2000, 'partsupp': 8000, 'orders': 15000, 'lineitem': 60175}`
- DAY date: `1995-09-16`
- Запуск: отдельный Compose-проект `module2-release`, порты 8082/15433
