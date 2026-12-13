"""Обёртка над psql: локальный клиент или контейнер PostgreSQL."""

from __future__ import annotations

import os
import pathlib
import shutil
import subprocess

from .env import ROOT, load_env

COMPOSE = ROOT / "docker" / "compose.yaml"


class PsqlClient:
    def __init__(self, db: str | None = None, project: str | None = None, env: dict[str, str] | None = None):
        self.settings = env or load_env()
        self.db = db or self.settings["POSTGRES_DB"]
        self.project = project
        self.env = dict(os.environ)
        self.env.update(
            {
                "PGHOST": "localhost",
                "PGPORT": self.settings["POSTGRES_PORT"],
                "PGUSER": self.settings["POSTGRES_USER"],
                "PGPASSWORD": self.settings["POSTGRES_PASSWORD"],
                "PGCLIENTENCODING": "UTF8",
            }
        )
        self.local = shutil.which("psql") is not None

    def _base(self) -> list[str]:
        if self.local:
            return ["psql", "-X", "-q", "-v", "ON_ERROR_STOP=1"]
        cmd = ["docker", "compose", "-f", str(COMPOSE)]
        if self.project:
            cmd += ["-p", self.project]
        cmd += ["exec", "-T", "postgres", "psql", "-X", "-q", "-v", "ON_ERROR_STOP=1"]
        return cmd

    def _env(self) -> dict[str, str]:
        if self.local:
            return self.env
        env = dict(os.environ)
        env["PGPASSWORD"] = self.settings["POSTGRES_PASSWORD"]
        return env

    def psql(
        self,
        *,
        sql: str | None = None,
        file: str | pathlib.Path | None = None,
        db: str | None = None,
        tuples: bool = True,
        check: bool = True,
        echo: bool = False,
    ) -> subprocess.CompletedProcess:
        cmd = self._base()
        cmd += ["-d", db or self.db]
        if tuples:
            cmd += ["-A", "-t", "-F", "|"]
        if self.local:
            cmd += ["-h", self.env["PGHOST"], "-p", self.env["PGPORT"], "-U", self.env["PGUSER"]]
        else:
            cmd += ["-U", self.settings["POSTGRES_USER"]]
        if file is not None:
            cmd += ["-f", str(file)]
        elif sql is not None:
            cmd += ["-c", sql]
        else:
            raise ValueError("нужен sql или file")
        result = subprocess.run(cmd, env=self._env(), cwd=str(ROOT), capture_output=True, text=True)
        if echo:
            print(result.stdout)
        if check and result.returncode != 0:
            raise RuntimeError(f"psql завершился с кодом {result.returncode}:\n{result.stdout}\n{result.stderr}")
        return result

    def scalar(self, sql: str, db: str | None = None) -> str:
        out = self.psql(sql=sql, db=db).stdout.strip().splitlines()
        return out[0] if out else ""

    def rows(self, sql: str, db: str | None = None) -> list[list[str]]:
        text = self.psql(sql=sql, db=db).stdout.strip()
        return [line.split("|") for line in text.splitlines() if line]

    def ensure_database(self, name: str) -> None:
        exists = self.scalar(f"SELECT 1 FROM pg_database WHERE datname = '{name}'", db="postgres")
        if exists != "1":
            self.psql(sql=f'CREATE DATABASE "{name}"', db="postgres")

    def reset_schemas(self, schemas: tuple[str, ...] = ("stg", "dds", "audit"), db: str | None = None) -> None:
        names = ", ".join(f'"{s}"' for s in schemas)
        self.psql(sql=f"DROP SCHEMA IF EXISTS {names} CASCADE", db=db or self.db)

    def seed(self, file: str | pathlib.Path, db: str) -> None:
        self.psql(file=file, db=db)
