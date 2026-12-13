"""Сброс тестовых схем и создание служебных баз."""
from __future__ import annotations

import argparse
import sys

from lib.env import load_env
from lib.psql import PsqlClient


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--db", default=None, help="warehouse | hist_target")
    parser.add_argument("--project", default=None, help="Compose project для release")
    parser.add_argument("--yes", action="store_true", required=True)
    args = parser.parse_args(argv)
    env = load_env()
    pg = PsqlClient(db=args.db, project=args.project, env=env)
    pg.ensure_database("hist_source")
    pg.ensure_database("hist_target")
    pg.reset_schemas(db=args.db or env["POSTGRES_DB"])
    print(f"OK: схемы stg/dds/audit удалены в {args.db or env['POSTGRES_DB']}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
