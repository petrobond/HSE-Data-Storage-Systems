"""Ожидание готовности Trino и PostgreSQL."""
from __future__ import annotations

import argparse
import sys

from lib.env import load_env, trino_url
from lib.psql import PsqlClient
from lib.trino import TrinoClient, TrinoError


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--history", action="store_true", help="ждать trino-history")
    parser.add_argument("--timeout", type=int, default=240)
    args = parser.parse_args(argv)
    env = load_env()
    url = trino_url(history=args.history, env=env)
    try:
        TrinoClient(url, user=env["TRINO_USER"]).wait_ready(args.timeout)
        pg = PsqlClient(env=env)
        if pg.scalar("SELECT 1") != "1":
            raise RuntimeError("PostgreSQL не ответил")
    except (TrinoError, RuntimeError) as exc:
        print(f"FAIL: {exc}", file=sys.stderr)
        return 2
    print(f"OK: {url} и PostgreSQL готовы")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
