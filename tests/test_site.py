"""Checks login, roles and messages against a separate test database (see run_tests.py)."""
import os
import re
import secrets
import sys

os.environ.update(DB_HOST=os.environ.get("TEST_PGHOST", "127.0.0.1"), DB_PORT=os.environ.get("TEST_PGPORT", "5432"),
                  DB_NAME=os.environ["TEST_DB"], DB_USER=os.environ.get("TEST_PGUSER", "postgres"),
                  DB_PASSWORD=os.environ.get("TEST_PGPASSWORD", ""), SECRET_KEY="test")
site = os.path.abspath(sys.argv[1])
os.chdir(site)
sys.path.insert(0, site)
from app import app  # noqa: E402

pw = secrets.token_hex(8)
run = app.test_cli_runner()
print(run.invoke(args=["set-password", "admin@example.org", "--password", pw]).output.strip())
print(run.invoke(args=["set-password", "all-viewers", "--password", pw]).output.strip())


def check(name, ok):
    print("ok  " if ok else "FAIL", name)


def token(c, url="/login"):
    return re.search(r'name="csrf" value="(\w+)"', c.get(url).text).group(1)


def login(email, nxt=""):
    c = app.test_client()
    return c, c.post("/login" + nxt, data={"csrf": token(c), "email": email, "password": pw})


c = app.test_client()
r = c.get("/")
check("film list, 11 films", r.status_code == 200 and r.text.count('class="card"') == 11)
check("search", c.get("/?q=один").text.count('class="card"') == 2)
check("english search", c.get("/?q=home alone").text.count('class="card"') == 2 and c.get("/?q=INCEPTION").text.count('class="card"') == 1)
from db import query
with app.app_context():
    from translations import ENGLISH
    vals = [v for r in query("SELECT title, genre FROM movies") for v in r.values()] + [r["name"] for r in query("SELECT name FROM halls")]
check("every film, genre and hall is translated", all(v in ENGLISH for v in vals))
check("no Russian on public pages", not any(re.search("[А-Яа-яЁё]", re.sub(r'(value|href)="[^"]*"', "", c.get(u).text)) for u in ["/"] + [f"/films/{i}" for i in range(1, 13)]))
check("search with % is literal", "No films found" in c.get("/?q=%25").text)
check("genre filter", c.get("/?genre=Комедия").text.count('class="card"') == 2)
check("bad date ignored", c.get("/?date=abc").status_code == 200)
with app.app_context():
    tomorrow = query("SELECT (CURRENT_DATE + 1)::text AS day")[0]["day"]
check("date filter", c.get(f"/?date={tomorrow}").text.count('class="card"') == 5)
check("film page", "96 seats free" in c.get("/films/1").text or "seats free" in c.get("/films/1").text)
check("film without sessions", "no upcoming sessions" in c.get("/films/12").text)
check("unknown film 404", c.get("/films/999").status_code == 404)
r = c.get("/admin/bookings")
check("admin closed for guests", r.status_code == 302 and "/login" in r.location)
check("post without token", c.post("/login", data={"email": "a"}).status_code == 400)
check("wrong password", "Wrong email" in c.post("/login", data={"csrf": token(c), "email": "admin@example.org", "password": "x"}).text)
v, r = login("VIEWER1@example.org")
check("viewer login", r.status_code == 302 and r.location == "/")
check("admin closed for viewers", v.get("/admin/bookings").status_code == 403)
a, r = login("admin@example.org", "?next=/admin/bookings")
check("admin login", r.location == "/admin/bookings" and a.get("/admin/bookings").text.count("<tr>") == 51)
_, r = login("admin@example.org", "?next=//evil.example")
check("no redirect to other sites", r.location == "/admin/bookings")
n = app.test_client()
t = token(n, "/register")
bad = n.post("/register", data={"csrf": t, "full_name": " ", "email": "abc", "phone": "hello", "password": "1"}).text
check("register errors", bad.count('class="err"') == 4)
dup = n.post("/register", data={"csrf": t, "full_name": "A", "email": "Viewer1@example.org", "password": pw}).text
check("duplicate email", "email is already registered" in dup)
dup = n.post("/register", data={"csrf": t, "full_name": "A", "email": "z@example.org", "phone": "+7 700 000 00 01", "password": pw}).text
check("duplicate phone", "phone is already registered" in dup)
r = n.post("/register", data={"csrf": t, "full_name": "<b>Test</b>", "email": "new@example.org", "password": pw, "role": "admin"})
check("register", r.status_code == 302 and "&lt;b&gt;Test" in n.get("/profile").text)
check("cannot register as admin", n.get("/admin/bookings").status_code == 403)
check("logout", "logged out" in n.post("/logout", data={"csrf": token(n, "/")}, follow_redirects=True).text)
os.environ["DB_PORT"] = "0"
r = v.get("/")
check("database down page", r.status_code == 503 and "database is unavailable" in r.text)
