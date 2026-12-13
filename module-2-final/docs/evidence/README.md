# Свидетельства модуля 2

| Файл | Что подтверждает |
|---|---|
| `environment.md` | Версии Trino/PostgreSQL, каталоги, `system.execute`, `system.query`, TRUNCATE, контрольный хеш |
| `profile_tiny.md` | Фактический профиль `tpch.tiny`, выбранные даты, Q9 baseline |
| `tests_report_summary.md` | Сводка: 83 проверки, 0 провалов |
| `tests_report_full.md` | M/D/F + повтор FULL |
| `tests_report_day.md` | J1–J5, включая FULL↔DAY |
| `tests_report_history.md` | X3–X4 и M2 на контрольном примере |
| `tests_report_replay.md` | X1–X2: порядок дней, обрыв и восстановление |
| `tests_report_mutations.md` | X5: контрольные ошибки |
| `tests_report_negative.md` | F1 negative inputs и D3 ограничения |
| `tests_report_release.md` | P1: чистая сборка и отдельный Compose-проект |
| `protocol.md` | События, сверка и Q9 последнего запуска |
| `release_protocol.md` | Чистый проект, SHA-256 сдаваемого файла |
| `plans/` | X6, если выполнен; иначе эксперимент отложен |

Отчёты создаются командами `make test-*`, `make evidence` и
`python3 tests/run_tests.py --suite ...`. Сырые полные журналы в Git не входят.

