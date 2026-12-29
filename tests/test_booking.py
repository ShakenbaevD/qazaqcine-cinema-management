"""Booking checks. Runs on a separate test database (see run_tests.py)."""
import os
import re
import secrets
import sys
from concurrent.futures import ThreadPoolExecutor

os.environ.update(DB_HOST=os.environ.get("TEST_PGHOST", "127.0.0.1"), DB_PORT=os.environ.get("TEST_PGPORT", "5432"),
                  DB_NAME=os.environ["TEST_DB"], DB_USER=os.environ.get("TEST_PGUSER", "postgres"),
                  DB_PASSWORD=os.environ.get("TEST_PGPASSWORD", ""), SECRET_KEY="test")
site = os.path.abspath(sys.argv[1])
os.chdir(site)
sys.path.insert(0, site)
from app import app  # noqa: E402
from db import get_db, query, query_one  # noqa: E402

pw = secrets.token_hex(8)
run = app.test_cli_runner()
run.invoke(args=["set-password", "admin@example.org", "--password", pw])
run.invoke(args=["set-password", "all-viewers", "--password", pw])


def check(name, ok):
    print("ok  " if ok else "FAIL", name)


def sql(text, params=None):
    with app.app_context():
        return query_one(text, params)


def token(c, url):
    return re.search(r'name="csrf" value="(\w+)"', c.get(url).text).group(1)


def login(n):
    c = app.test_client()
    c.post("/login", data={"csrf": token(c, "/login"), "email": f"viewer{n}@example.org", "password": pw})
    return c


def post(c, url, **data):
    return c.post(url, data={"csrf": token(c, "/profile"), **data}, follow_redirects=True).text


show = sql("SELECT s.* FROM screenings s WHERE starts_at > now() + interval '1 day' AND NOT EXISTS (SELECT 1 FROM bookings b WHERE b.screening_id = s.screening_id) ORDER BY starts_at LIMIT 1")
sid, url = show["screening_id"], f"/sessions/{show['screening_id']}"
with app.app_context():
    free = [r["seat_id"] for r in query("SELECT seat_id FROM seats WHERE hall_id = %s ORDER BY 1", (show["hall_id"],))]
    alien = query_one("SELECT seat_id FROM seats WHERE hall_id <> %s LIMIT 1", (show["hall_id"],))["seat_id"]
count = lambda: sql("SELECT count(*) n FROM bookings")["n"]  # noqa: E731

guest, a, b = app.test_client(), login(1), login(2)
page = guest.get(url).text
check("guest sees 96 free seats and a login button", page.count('name="seat"') == 96 and "disabled>" not in page and "Log in to book" in page)
r = guest.post(url, data={"csrf": token(guest, "/login"), "seat": free[0]})
check("guest cannot book", "/login" in r.location and count() == 180)
check("book two seats", "2 seats are booked" in post(a, url, seat=[free[0], free[1]]) and count() == 182)
row = sql("SELECT * FROM bookings ORDER BY booking_id DESC LIMIT 1")
check("saved as reserved for this user", row["status"] == "reserved" and row["user_id"] == 1)
check("own seats are marked", a.get(url).text.count("already yours") == 2 and b.get(url).text.count(", taken") == 2)
check("taken seat refused, whole order rolled back", "just booked" in post(b, url, seat=[free[5], free[1]]) and count() == 182)
check("seat of another hall refused", "not in the hall" in post(b, url, seat=alien) and count() == 182)
check("unknown seat refused", "not in the hall" in post(b, url, seat=99999999) and count() == 182)
check("no seats", "Choose from 1" in post(b, url) and "Choose from 1" in post(b, url, seat="abc"))
check("too many seats", "Choose from 1" in post(b, url, seat=free[10:17]) and count() == 182)
old = sql("SELECT screening_id FROM screenings WHERE starts_at < now() LIMIT 1")["screening_id"]
check("started session refused", "already started" in post(b, f"/sessions/{old}", seat=1) and count() == 182)
check("unknown session 404", guest.get("/sessions/99999").status_code == 404)

people = [login(n) for n in range(3, 11)]
forms = [(c, token(c, "/profile")) for c in people]
with ThreadPoolExecutor(8) as ex:
    got = list(ex.map(lambda x: x[0].post(url, data={"csrf": x[1], "seat": free[20]}).location, forms))
check("8 people click one seat, 1 wins", sum(x == "/bookings" for x in got) == 1 and count() == 183)

mine = a.get("/bookings").text
bid = row["booking_id"]
check("my bookings shows my booking", f"Booking no. {bid}<" in mine)
check("other viewer does not see it", f"Booking no. {bid}<" not in b.get("/bookings").text)
check("other viewer cannot cancel it", "be cancelled" in post(b, f"/bookings/{bid}/cancel") and sql("SELECT status FROM bookings WHERE booking_id=%s", (bid,))["status"] == "reserved")
check("cancel own", "seat is free again" in post(a, f"/bookings/{bid}/cancel") and sql("SELECT status FROM bookings WHERE booking_id=%s", (bid,))["status"] == "cancelled")
check("cancel twice refused", "be cancelled" in post(a, f"/bookings/{bid}/cancel"))
check("freed seat can be booked again", "seat is booked" in post(b, url, seat=row["seat_id"]))
paid = sql("SELECT booking_id, user_id FROM bookings JOIN screenings USING (screening_id) WHERE status='paid' AND starts_at > now() + interval '1 day' AND user_id <= 10 LIMIT 1")
check("paid booking cannot be cancelled", "be cancelled" in post(login(paid["user_id"]), f"/bookings/{paid['booking_id']}/cancel"))
check("cancel link opened directly", a.get(f"/bookings/{bid}/cancel").status_code == 405)
check("guest pages need login", all("/login" in guest.get(u).location for u in ("/bookings", "/profile")))
adm = app.test_client()
adm.post("/login", data={"csrf": token(adm, "/login"), "email": "admin@example.org", "password": pw})
check("admin sees the new booking", f"<td>{sql('SELECT max(booking_id) n FROM bookings')['n']}</td>" in adm.get("/admin/bookings").text)
check("profile saved", "profile is saved" in post(a, "/profile", full_name="Aliya Kim", phone="+7 701 555 66 77", role="admin") and sql("SELECT full_name, phone, role FROM users WHERE user_id=1") == {"full_name": "Aliya Kim", "phone": "+77015556677", "role": "viewer"})
check("profile errors", "already registered" in post(a, "/profile", full_name="A", phone="+77000000002") and "Enter your name" in post(a, "/profile", full_name=" "))
