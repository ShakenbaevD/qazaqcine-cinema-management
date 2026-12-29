"""Dashboard / Analytics in the admin panel.

The dashboard reads its queries from sql/12_dashboard.sql. The file has five
named blocks (kpi, daily, movie_revenue, hall_occupancy, movie_table). They run in one
read-only transaction, so the whole page shows one snapshot of the data.
Refresh sends the filter form again, so every number is read from PostgreSQL anew.
"""
from datetime import date, datetime, timedelta
from pathlib import Path

import psycopg
from flask import Blueprint, render_template, request

from auth import admin_required
from db import get_db, query, query_one

bp = Blueprint("dashboard", __name__, url_prefix="/admin/dashboard")
bp.before_request(admin_required(lambda: None))

SQL_FILE = Path(__file__).with_name("sql") / "12_dashboard.sql"


def load_queries():
    """{name: sql} from the blocks that start with '-- name: '."""
    text = SQL_FILE.read_text(encoding="utf-8-sig").replace("\r\n", "\n")
    _setup, *blocks = text.split("\n-- name: ")
    return {name.strip(): sql for name, sql in (b.split("\n", 1) for b in blocks)}


def load_dashboard(date_from, date_to, hall_id):
    params = {"date_from": date_from, "date_to": date_to, "hall_id": hall_id}
    data = {}
    conn = get_db()
    with conn.transaction():
        conn.execute("SET TRANSACTION ISOLATION LEVEL REPEATABLE READ, READ ONLY")
        for name, sql in load_queries().items():
            cur = conn.execute(sql, params)
            data[name] = cur.fetchone() if name == "kpi" else cur.fetchall()
    return data


def read_date(name, default):
    try:
        return date.fromisoformat(request.args.get(name, ""))
    except ValueError:
        return default


@bp.get("/")
def index():
    halls = query("SELECT hall_id, name FROM halls ORDER BY hall_id")
    # By default the whole schedule is shown.
    span = query_one("SELECT min(starts_at)::date AS first, max(starts_at)::date AS last FROM screenings")
    today = date.today()
    last = span["last"] or today
    first = max(span["first"] or today, last - timedelta(days=366))
    date_from = read_date("from", first)
    date_to = read_date("to", last)
    hall_id = request.args.get("hall", type=int)
    if hall_id not in {h["hall_id"] for h in halls}:
        hall_id = None

    error = data = None
    if date_from > date_to:
        error = "The start date is later than the end date."
    elif (date_to - date_from).days > 366:
        error = "Choose a period of one year or less."
    else:
        try:
            data = load_dashboard(date_from, date_to, hall_id)
        except psycopg.OperationalError:
            raise  # the app shows "The database is unavailable"
        except psycopg.Error:
            error = "The data could not be loaded. Please press Refresh."
    return render_template("admin/dashboard.html", data=data, error=error, halls=halls,
                           date_from=date_from, date_to=date_to, hall_id=hall_id,
                           updated=datetime.now())
