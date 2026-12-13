# Итоговое ДЗ модуля 2 — DDS/Data Vault на Trino и PostgreSQL.
SHELL := /bin/bash

-include .env

TRINO_PORT ?= 8080
TRINO_HISTORY_PORT ?= 8081
TRINO_USER ?= guest
POSTGRES_PORT ?= 15432
POSTGRES_USER ?= trino
POSTGRES_PASSWORD ?= trino
POSTGRES_DB ?= warehouse
export TRINO_PORT TRINO_HISTORY_PORT TRINO_USER POSTGRES_PORT POSTGRES_USER POSTGRES_PASSWORD POSTGRES_DB

COMPOSE := docker compose -f docker/compose.yaml
TRINO_URL ?= http://localhost:$(TRINO_PORT)
TRINO_HISTORY_URL ?= http://localhost:$(TRINO_HISTORY_PORT)
RELEASE_FILE := dist/Бондарев_Петр_Итоговое_ДЗ_модуль_2_DDS_Data_Vault_Trino.sql

.PHONY: help up up-history wait wait-history down probe profile model build run reset \
        test test-full test-day test-replay test-history test-mutations test-negative test-plans \
        test-release evidence release-check clean

help:
	@grep -E '^[a-zA-Z_-]+:.*?## .*$$' $(MAKEFILE_LIST) | awk 'BEGIN{FS=":.*?## "}{printf "  \033[36m%-16s\033[0m %s\n", $$1, $$2}'

up: ## Поднять Trino и PostgreSQL
	$(COMPOSE) up -d

up-history: ## Поднять отдельный Trino для истории и сбоев
	$(COMPOSE) --profile history up -d

wait: ## Дождаться готовности основного стенда
	python3 src/wait_ready.py

wait-history: ## Дождаться готовности history-стенда
	python3 src/wait_ready.py --history

down: ## Остановить контейнеры
	$(COMPOSE) --profile history down

probe: ## Проверить возможности Trino и записать environment.md
	python3 src/probe_environment.py

profile: ## Профилировать tpch.tiny и записать expected_profile.json
	python3 src/profile_tiny.py --write

model: ## Сгенерировать expected_schema.json и ER-диаграмму
	python3 scripts/export_expected_schema.py --write
	python3 scripts/make_model_diagram.py

build: ## Собрать единый SQL в dist/
	python3 scripts/gen_verify_schema.py
	python3 scripts/build_sql.py

run: ## Выполнить файл: make run FILE=... [MODE=DAY DAY=YYYY-MM-DD]
	python3 src/run_sql.py --file "$(FILE)" --mode "$(or $(MODE),FULL)" $(if $(DAY),--date $(DAY))

reset: ## Удалить схемы stg/dds/audit в тестовой БД
	python3 src/reset_schemas.py --yes

test: test-full test-day test-replay test-mutations ## Все обязательные и расширенные проверки, кроме X6

test-full: ## M1-M3, D1-D3, F1-F3 на full (с повтором F3)
	python3 tests/run_tests.py --suite full --rerun

test-day: ## J1-J5; дата обязательна: make test-day DAY=YYYY-MM-DD
	python3 tests/run_tests.py --suite day --date "$(DAY)"

test-replay: ## X1-X2
	python3 tests/run_tests.py --suite replay

test-history: up-history wait-history ## X3-X4 на history-стенде
	python3 tests/run_tests.py --suite history

test-mutations: ## X5
	python3 tests/run_tests.py --suite mutations

test-negative: up-history wait-history ## F1 negative inputs и D3 ограничения
	python3 tests/run_tests.py --suite negative

test-plans: ## X6 (опционально)
	python3 tests/run_tests.py --suite plans

test-release: ## P1: чистая сборка и запуск в отдельном Compose-проекте
	python3 tests/run_tests.py --suite release

evidence: ## Собрать протокол и свидетельства
	python3 scripts/collect_evidence.py

release-check: ## Проверить сдаваемый файл
	python3 scripts/check_release_file.py "$(RELEASE_FILE)"

clean: ## Удалить генерируемые файлы сборки
	rm -rf build/generated
