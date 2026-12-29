"""Run integration checks in temporary databases on a dedicated PostgreSQL server."""
import os
import re
import secrets
import subprocess
import sys
from contextlib import contextmanager
from pathlib import Path

import psycopg
from psycopg import sql

ROOT = Path(__file__).resolve().parents[1]
SUITES = {"test_site": 26, "test_booking": 25, "test_admin": 43, "test_dashboard": 20}
SERVER = {
    "host": os.getenv("TEST_PGHOST", "127.0.0.1"),
    "port": os.getenv("TEST_PGPORT", "5432"),
    "user": os.getenv("TEST_PGUSER", "postgres"),
    "password": os.environ["TEST_PGPASSWORD"],
    "connect_timeout": 8,
}


@contextmanager
def fresh_database():
    # Drop only a database created by this context. Never reuse a fixed name.
    name = "qc_test_" + secrets.token_hex(10)
    ident = sql.Identifier(name)
    with psycopg.connect(**SERVER, dbname="postgres", autocommit=True) as master:
        master.execute(sql.SQL(
            "CREATE DATABASE {} TEMPLATE template0 ENCODING 'UTF8' "
            "LOCALE_PROVIDER icu ICU_LOCALE 'ru-RU'"
        ).format(ident))
        try:
            with psycopg.connect(**SERVER, dbname=name, autocommit=True) as conn:
                for path in sorted((ROOT / "db" / "init").glob("*.sql")):
                    conn.execute(path.read_text(encoding="utf-8-sig"))
            yield name
        finally:
            master.execute(sql.SQL("DROP DATABASE {}").format(ident))


def verify_sql(name):
    with psycopg.connect(**SERVER, dbname=name, autocommit=True) as conn:
        examples = ROOT / "db" / "examples"
        for path in sorted(examples.glob("*.sql")):
            cur = conn.execute(path.read_text(encoding="utf-8-sig"))
            if path.name == "queries.sql":
                count = int(cur.description is not None)
                while cur.nextset():
                    count += int(cur.description is not None)
                if count != 30:
                    raise RuntimeError(f"Expected 30 queries, got {count}")
        actual = conn.execute("""
            SELECT (SELECT count(*) FROM movies), (SELECT count(*) FROM seats),
                   (SELECT count(*) FROM screenings), (SELECT count(*) FROM bookings),
                   count(*), sum(paid_kzt) FROM tickets
        """).fetchone()
        if actual != (12, 288, 105, 180, 110, 225400):
            raise RuntimeError(f"Unexpected state after SQL examples: {actual}")
        conn.execute((ROOT / "tests" / "integrity.sql").read_text(encoding="utf-8"))
        print("SQL: 30 queries, transaction and access demos, seed totals and integrity passed", flush=True)


def main():
    total = 0
    failed = False
    for suite, expected in SUITES.items():
        with fresh_database() as name:
            if suite == "test_site":
                verify_sql(name)
            env = dict(os.environ, TEST_DB=name, PYTHONIOENCODING="utf-8")
            run = subprocess.run(
                [sys.executable, str(ROOT / "tests" / f"{suite}.py"), str(ROOT / "app")],
                capture_output=True, text=True, encoding="utf-8", env=env, timeout=180,
            )
            passed = len(re.findall(r"^ok\s", run.stdout, re.M))
            errors = len(re.findall(r"^FAIL\s", run.stdout, re.M))
            ok = run.returncode == 0 and passed == expected and errors == 0
            if not ok:
                print(run.stdout, run.stderr, file=sys.stderr)
            print(f"{suite}: {passed}/{expected} passed, {errors} failed", flush=True)
            failed |= not ok
            total += passed
    print(f"Web checks: {total}/{sum(SUITES.values())} passed")
    return int(failed)


if __name__ == "__main__":
    raise SystemExit(main())
