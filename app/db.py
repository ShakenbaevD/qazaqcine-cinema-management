"""PostgreSQL access. One connection per request, plain SQL everywhere."""
import os

import psycopg
from flask import g
from psycopg.rows import dict_row


def get_db():
    if "db" not in g:
        g.db = psycopg.connect(
            host=os.getenv("DB_HOST", "localhost"),
            port=os.getenv("DB_PORT", "5432"),
            dbname=os.getenv("DB_NAME", "cinema"),
            user=os.getenv("DB_USER", "postgres"),
            password=os.getenv("DB_PASSWORD", ""),
            connect_timeout=3,
            options="-c timezone=Asia/Almaty",
            row_factory=dict_row,
            autocommit=True,
        )
    return g.db


def close_db(_error=None):
    conn = g.pop("db", None)
    if conn is not None:
        conn.close()


def like_pattern(search):
    """Pattern for ILIKE. % and _ typed by the user are ordinary characters."""
    return "%" + search.replace("\\", "\\\\").replace("%", "\\%").replace("_", "\\_") + "%"


def query(sql, params=None):
    """Return all rows as dictionaries."""
    return get_db().execute(sql, params).fetchall()


def query_one(sql, params=None):
    """Return one row, or None."""
    return get_db().execute(sql, params).fetchone()
