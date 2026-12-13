"""Минимальный клиент Trino REST без сторонних пакетов.

Работает с coordinator по протоколу /v1/statement: POST запускает запрос,
последующие GET nextUri забирают страницы результата. Ошибки Trino
преобразуются в TrinoError с исходным текстом сервера.
"""

from __future__ import annotations

import json
import pathlib
import time
import urllib.error
import urllib.parse
import urllib.request
from dataclasses import dataclass, field

from .sqlsplit import Statement, split_statements


class TrinoError(Exception):
    def __init__(self, message: str, *, error_code: int | None = None, sql: str = "", query_id: str = ""):
        super().__init__(message)
        self.message = message
        self.error_code = error_code
        self.sql = sql
        self.query_id = query_id


@dataclass
class TrinoResult:
    columns: list[str] = field(default_factory=list)
    rows: list[tuple] = field(default_factory=list)
    stats: dict = field(default_factory=dict)
    query_id: str = ""


@dataclass
class Executed:
    statement: Statement
    result: TrinoResult
    seconds: float


class TrinoClient:
    def __init__(self, url: str, user: str = "guest", session: dict[str, str] | None = None, timeout: int = 600):
        self.url = url.rstrip("/")
        self.user = user
        self.session = {}
        if session:
            self.session.update(session)
        self.timeout = timeout

    def _headers(self) -> dict[str, str]:
        headers = {
            "X-Trino-User": self.user,
            "X-Trino-Source": "module2-dds",
            "Content-Type": "text/plain; charset=utf-8",
            "Accept": "application/json",
        }
        if self.session:
            headers["X-Trino-Session"] = ",".join(f"{k}={v}" for k, v in self.session.items())
        return headers

    def _read_json(self, request: urllib.request.Request) -> dict:
        try:
            with urllib.request.urlopen(request, timeout=self.timeout) as response:
                body = response.read().decode("utf-8")
        except urllib.error.HTTPError as exc:
            body = exc.read().decode("utf-8", errors="replace")
            raise TrinoError(f"HTTP {exc.code}: {body[:2000]}", error_code=exc.code) from exc
        except urllib.error.URLError as exc:
            raise TrinoError(f"Trino недоступен: {exc.reason}") from exc
        try:
            return json.loads(body)
        except json.JSONDecodeError as exc:
            raise TrinoError(f"Некорректный ответ Trino: {body[:500]}") from exc

    def execute(self, sql: str, fetch: bool = True) -> TrinoResult:
        payload = sql.encode("utf-8")
        request = urllib.request.Request(
            f"{self.url}/v1/statement",
            data=payload,
            headers=self._headers(),
            method="POST",
        )
        data = self._read_json(request)
        result = TrinoResult()
        next_uri = data.get("nextUri")
        query_id = data.get("id", "")
        result.query_id = query_id
        while True:
            if data.get("error"):
                err = data["error"]
                raise TrinoError(
                    err.get("message", "Trino error"),
                    error_code=err.get("errorCode"),
                    sql=sql,
                    query_id=query_id,
                )
            if data.get("columns"):
                result.columns = [col.get("name", "") for col in data["columns"]]
            for row in data.get("data") or []:
                result.rows.append(tuple(row))
            if data.get("stats"):
                result.stats = data["stats"]
            next_uri = data.get("nextUri")
            if not next_uri or not fetch:
                break
            request = urllib.request.Request(next_uri, headers=self._headers(), method="GET")
            data = self._read_json(request)
        return result

    def execute_file(self, path: pathlib.Path | str, stop_after: int | None = None) -> list[Executed]:
        text = pathlib.Path(path).read_text(encoding="utf-8")
        executed: list[Executed] = []
        for statement in split_statements(text):
            if stop_after is not None and statement.ordinal > stop_after:
                break
            started = time.monotonic()
            result = self.execute(statement.text)
            executed.append(Executed(statement=statement, result=result, seconds=time.monotonic() - started))
        return executed

    def scalar(self, sql: str) -> str:
        result = self.execute(sql)
        if not result.rows:
            return ""
        return "" if result.rows[0][0] is None else str(result.rows[0][0])

    def rows(self, sql: str) -> list[tuple]:
        return self.execute(sql).rows

    def wait_ready(self, timeout: int = 240) -> None:
        deadline = time.monotonic() + timeout
        last: Exception | None = None
        while time.monotonic() < deadline:
            try:
                request = urllib.request.Request(f"{self.url}/v1/info", headers={"Accept": "application/json"})
                with urllib.request.urlopen(request, timeout=10) as response:
                    info = json.loads(response.read().decode("utf-8"))
                if not info.get("starting", True):
                    self.execute("SELECT 1")
                    return
            except Exception as exc:  # noqa: BLE001 - ждём любой ответ координатора
                last = exc
            time.sleep(1)
        raise TrinoError(f"Trino не готов за {timeout} с: {last}")

    def close(self) -> None:  # совместимость с контекстным использованием
        return None
