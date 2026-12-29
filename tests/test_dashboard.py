"""Dashboard checks. Runs on a separate test database (see run_tests.py). Usage: test_dashboard.py <site folder>"""
import os, re, sys
os.environ.update(DB_HOST=os.environ.get("TEST_PGHOST", "127.0.0.1"), DB_PORT=os.environ.get("TEST_PGPORT", "5432"),
                  DB_NAME=os.environ["TEST_DB"], DB_USER=os.environ.get("TEST_PGUSER", "postgres"),
                  DB_PASSWORD=os.environ.get("TEST_PGPASSWORD", ""), SECRET_KEY="test")
site = os.path.abspath(sys.argv[1]); os.chdir(site); sys.path.insert(0, site)
from app import app
import psycopg
import secrets
PW = secrets.token_hex(8)
_r = app.test_cli_runner()
_r.invoke(args=["set-password", "admin@example.org", "--password", PW])
_r.invoke(args=["set-password", "all-viewers", "--password", PW])
db = psycopg.connect(host=os.environ["DB_HOST"], port=os.environ["DB_PORT"], user=os.environ["DB_USER"],
                     password=os.environ["DB_PASSWORD"], dbname=os.environ["DB_NAME"], autocommit=True)
fails = 0
def check(name, ok):
    global fails; fails += not ok; print(("ok   " if ok else "FAIL ") + name)
def login(email):
    c = app.test_client(); t = re.search(r'name="csrf" value="(\w+)"', c.get("/login").text).group(1)
    c.post("/login", data={"csrf": t, "email": email, "password": PW}); return c
def kpi(html, label):
    m = re.search(label + r'</span><b>([^<]+)</b>', html); return m.group(1) if m else None
a = login("admin@example.org")
r = a.get("/admin/dashboard/"); h = r.text
check("dashboard opens", r.status_code == 200)
check("no sample notice", "Sample data" not in h)
for lab in ("Revenue", "Tickets sold", "Seats booked", "Sessions", "Seats filled"):
    check("KPI " + lab, kpi(h, lab) is not None)
total = db.execute("SELECT count(*) FROM bookings WHERE status IN ('reserved','paid')").fetchone()[0]
check("seats booked = database count", kpi(h, "Seats booked").replace(" ", "") == str(total))
rev = db.execute("SELECT sum(paid_kzt)::int FROM tickets").fetchone()[0]
check("revenue = sum of tickets", kpi(h, "Revenue").replace("\xa0", "").replace(" ", "").replace("₸", "") == str(rev))
check("3 charts and table", h.count("<section class=\"chart") == 3 and "Films in detail" in h and "<tfoot>" in h)
check("English titles", "Interstellar" in h and "Интерстеллар" not in h and "Итого" not in h)
# Hall filter
h1 = a.get("/admin/dashboard/?hall=1").text
check("hall filter changes sessions", kpi(h1, "Sessions") != kpi(h, "Sessions"))
check("hall filter keeps choice", 'value="1" selected' in h1)
# Empty period and wrong dates
check("empty period message", "no sessions in this period" in a.get("/admin/dashboard/?from=2020-01-01&to=2020-01-05").text)
check("from after to", "start date is later" in a.get("/admin/dashboard/?from=2026-12-20&to=2026-12-10").text)
check("bad date falls back", a.get("/admin/dashboard/?from=abc").status_code == 200)
check("bad hall ignored", a.get("/admin/dashboard/?hall=999").status_code == 200)
# Viewer and guest can't open it
v = login("viewer1@example.org")
check("viewer gets 403", v.get("/admin/dashboard/").status_code == 403)
check("guest is sent to login", app.test_client().get("/admin/dashboard/").status_code in (302, 303))
# A new booking shows after Refresh
before = int(kpi(a.get("/admin/dashboard/").text, "Seats booked").replace(" ", ""))
show, seat = db.execute("""SELECT s.screening_id, f.seat_id FROM screenings s, free_seats(s.screening_id) f
                           WHERE s.starts_at > now() + interval '1 day' LIMIT 1""").fetchone()
t = re.search(r'name="csrf" value="(\w+)"', v.get(f"/sessions/{show}").text).group(1)
v.post(f"/sessions/{show}", data={"csrf": t, "seat": str(seat)})
after = int(kpi(a.get("/admin/dashboard/").text, "Seats booked").replace(" ", ""))
check(f"viewer booking counted after Refresh ({before} -> {after})", after == before + 1)
print("FAILED:", fails)
