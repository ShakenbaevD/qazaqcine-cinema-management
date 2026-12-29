"""Admin checks. Runs on a separate test database (see run_tests.py)."""
import os
import re
import secrets
import sys
from concurrent.futures import ThreadPoolExecutor
from datetime import date, timedelta

os.environ.update(DB_HOST=os.environ.get("TEST_PGHOST", "127.0.0.1"), DB_PORT=os.environ.get("TEST_PGPORT", "5432"),
                  DB_NAME=os.environ["TEST_DB"], DB_USER=os.environ.get("TEST_PGUSER", "postgres"),
                  DB_PASSWORD=os.environ.get("TEST_PGPASSWORD", ""), SECRET_KEY="test")
site = os.path.abspath(sys.argv[1])
os.chdir(site)
sys.path.insert(0, site)
from app import app  # noqa: E402
from db import query_one  # noqa: E402

pw = secrets.token_hex(8)
run = app.test_cli_runner()
run.invoke(args=["set-password", "admin@example.org", "--password", pw])
run.invoke(args=["set-password", "all-viewers", "--password", pw])


def check(name, ok):
    print("ok  " if ok else "FAIL", name)


def sql(text, params=None):
    with app.app_context():
        return query_one(text, params)


def token(c, url="/profile"):
    return re.search(r'name="csrf" value="(\w+)"', c.get(url).text).group(1)


def login(email):
    c = app.test_client()
    c.post("/login", data={"csrf": token(c, "/login"), "email": email, "password": pw})
    return c


def post(c, url, **data):
    r = c.post(url, data={"csrf": token(c), **data}, follow_redirects=True)
    return r.text.replace("&#39;", "'")


a, v, guest = login("admin@example.org"), login("viewer1@example.org"), app.test_client()
gets = ["/admin/", "/admin/bookings", "/admin/films", "/admin/films/new", "/admin/films/1", "/admin/halls", "/admin/halls/new",
        "/admin/halls/1", "/admin/sessions", "/admin/sessions?show=past", "/admin/sessions/new", "/admin/sessions/47", "/admin/viewers", "/admin/dashboard/"]
check("all pages open for admin", all(a.get(u, follow_redirects=True).status_code == 200 for u in gets))
check("all pages closed for viewers", all(v.get(u).status_code == 403 for u in gets))
check("all pages closed for guests", all("/login" in guest.get(u).location for u in gets))
posts = [r.rule.replace("<int:movie_id>", "1").replace("<int:hall_id>", "1").replace("<int:screening_id>", "47").replace("<int:booking_id>", "1")
         for r in app.url_map.iter_rules() if r.rule.startswith("/admin") and "POST" in r.methods]
t = token(v)
check(f"all {len(posts)} admin actions closed for viewers", len(posts) == 10 and all(v.post(u, data={"csrf": t, "status": "paid"}).status_code == 403 for u in posts))

# Admins manage bookings, they don't make them
check("My bookings only for viewers", ">My bookings<" not in a.get("/").text and ">My bookings<" in v.get("/").text and a.get("/bookings").location == "/admin/bookings")
n0 = sql("SELECT count(*) n FROM bookings")["n"]
check("admin cannot book", 'id="book"' not in a.get("/sessions/47").text and "Log in as a viewer" in post(a, "/sessions/47", seat=97) and sql("SELECT count(*) n FROM bookings")["n"] == n0)

# Bookings
res = sql("SELECT booking_id, price_kzt FROM bookings JOIN screenings USING (screening_id) WHERE status='reserved' ORDER BY 1 LIMIT 1")
b = res["booking_id"]
check("mark as paid creates a ticket", "is now paid" in post(a, f"/admin/bookings/{b}/status", status="paid") and sql("SELECT paid_kzt FROM tickets WHERE booking_id=%s", (b,))["paid_kzt"] == res["price_kzt"])
check("paid is final", "can't be changed" in post(a, f"/admin/bookings/{b}/status", status="cancelled") and "can't be changed" in post(a, f"/admin/bookings/{b}/status", status="paid"))
b2 = sql("SELECT booking_id FROM bookings WHERE status='reserved' ORDER BY 1 LIMIT 1")["booking_id"]
check("cancel", "is now cancelled" in post(a, f"/admin/bookings/{b2}/status", status="cancelled"))
check("strange status refused", a.post(f"/admin/bookings/{b2}/status", data={"csrf": token(a), "status": "x"}).status_code == 400)
check("status filter and search", "status paid" not in a.get("/admin/bookings?status=reserved").text and a.get(f"/admin/bookings?q={b}").text.count("<tr>") == 2)
check("pages", "Older" in a.get("/admin/bookings").text and a.get("/admin/bookings?page=4").text.count("<tr>") == 31 and a.get("/admin/bookings?page=99999999999999").status_code == 200)

# Films
film = dict(title="Dune", genre="Фантастика", duration_min="155", release_year="2021", age_rating="12+", poster_url="", description="")
check("add film", "film is saved" in post(a, "/admin/films/new", **film))
fid = sql("SELECT movie_id FROM movies WHERE title='Dune'")["movie_id"]
check("duplicate film", "already a film" in post(a, "/admin/films/new", **film | {"title": "dune "}))
bad = post(a, "/admin/films/new", **film | dict(title=" ", genre="x", duration_min="0", release_year="99", age_rating="5+"))
check("film errors", bad.count('class="err"') == 5)
check("edit film", "film is saved" in post(a, f"/admin/films/{fid}", **film | {"duration_min": "156"}) and sql("SELECT duration_min d FROM movies WHERE movie_id=%s", (fid,))["d"] == 156)
check("unknown film 404", a.get("/admin/films/9999").status_code == 404)
check("film with sessions not deleted", "has sessions" in post(a, "/admin/films/1/delete"))

# Halls
check("add hall with seats", "hall is saved" in post(a, "/admin/halls/new", name="IMAX", rows="5", seats="10") and sql("SELECT count(*) n FROM seats JOIN halls USING (hall_id) WHERE name='IMAX'")["n"] == 50)
hid = sql("SELECT hall_id FROM halls WHERE name='IMAX'")["hall_id"]
check("hall errors", "already a hall" in post(a, "/admin/halls/new", name="imax", rows="5", seats="5") and post(a, "/admin/halls/new", name="", rows="0", seats="99").count('class="err"') == 3)
check("rename hall", "hall is saved" in post(a, f"/admin/halls/{hid}", name="IMAX 2"))
check("hall with sessions not deleted, seats stay", "has sessions" in post(a, "/admin/halls/1/delete") and sql("SELECT count(*) n FROM seats WHERE hall_id=1")["n"] == 96)

# Sessions
day = date.today() + timedelta(days=40)
s = dict(movie_id=fid, hall_id=hid, starts_at=f"{day}T18:00", price="2500")
check("add session", "session is saved" in post(a, "/admin/sessions/new", **s))
sid = sql("SELECT screening_id FROM screenings WHERE hall_id=%s", (hid,))["screening_id"]
check("time saved as Almaty time", sql("SELECT to_char(starts_at AT TIME ZONE 'Asia/Almaty', 'HH24:MI') t FROM screenings WHERE screening_id=%s", (sid,))["t"] == "18:00")
check("overlap refused", "hall is busy from 18:00 to 20:36" in post(a, "/admin/sessions/new", **s | {"starts_at": f"{day}T20:30"}) and "hall is busy" in post(a, "/admin/sessions/new", **s | {"starts_at": f"{day}T16:00"}))
check("right after the film is fine", "session is saved" in post(a, "/admin/sessions/new", **s | {"starts_at": f"{day}T20:36"}))
check("longer film would overlap", "would overlap" in post(a, f"/admin/films/{fid}", **film | {"duration_min": "200"}))
check("past time refused", "in the future" in post(a, "/admin/sessions/new", **s | {"starts_at": "2025-01-01T10:00"}))
check("before release refused", "comes out in 2090" in (post(a, "/admin/films/new", **film | dict(title="Later", release_year="2090")) and post(a, "/admin/sessions/new", **s | dict(movie_id=sql("SELECT movie_id m FROM movies WHERE title='Later'")["m"], starts_at=f"{day}T10:00"))))
check("session errors", post(a, "/admin/sessions/new", movie_id="", hall_id="x", starts_at="abc", price="NaN").count('class="err"') == 4)
tok = token(a)
with ThreadPoolExecutor(6) as ex:
    list(ex.map(lambda m: a.post("/admin/sessions/new", data={"csrf": tok, **s, "starts_at": f"{day + timedelta(days=1)}T10:{m}"}).status_code, ["00", "05", "10", "15", "20", "25"]))
check("6 overlapping sessions at once, 1 saved", sql("SELECT count(*) n FROM screenings WHERE hall_id=%s AND starts_at::date=%s", (hid, day + timedelta(days=1)))["n"] == 1)
check("edit session", "session is saved" in post(a, f"/admin/sessions/{sid}", **s | dict(price="2600.50")) and float(sql("SELECT price_kzt p FROM screenings WHERE screening_id=%s", (sid,))["p"]) == 2600.5)
taken = sql("SELECT s.* FROM screenings s JOIN bookings b USING (screening_id) WHERE starts_at > now() AND status='paid' ORDER BY starts_at LIMIT 1")
post(a, f"/admin/sessions/{taken['screening_id']}", movie_id=fid, hall_id=hid, starts_at=f"{taken['starts_at']:%Y-%m-%dT%H:%M}", price="1")
now = sql("SELECT movie_id, hall_id FROM screenings WHERE screening_id=%s", (taken["screening_id"],))
check("film and hall of a booked session stay", now == {"movie_id": taken["movie_id"], "hall_id": taken["hall_id"]})
check("session with bookings not deleted", "has bookings" in post(a, f"/admin/sessions/{taken['screening_id']}/delete"))
old = sql("SELECT screening_id s FROM screenings WHERE starts_at < now() LIMIT 1")["s"]
check("started session can't be edited", "already started" in a.get(f"/admin/sessions/{old}", follow_redirects=True).text)

# The demo story: admin adds a session, viewer books, admin sees it and marks it as paid
check("viewer sees new film", "Dune" in v.get("/").text)
seat = sql("SELECT seat_id FROM seats WHERE hall_id=%s LIMIT 1", (hid,))["seat_id"]
check("viewer books it", "seat is booked" in post(v, f"/sessions/{sid}", seat=seat))
nb = sql("SELECT max(booking_id) n FROM bookings")["n"]
check("admin sees and confirms it", "Dune" in a.get(f"/admin/bookings?q={nb}").text and "is now paid" in post(a, f"/admin/bookings/{nb}/status", status="paid"))
check("viewer sees it as paid", "status paid" in v.get("/bookings").text)
check("delete empty session, hall blocked", "session is deleted" in post(a, f"/admin/sessions/{sql('SELECT max(screening_id) m FROM screenings')['m']}/delete") and "has sessions" in post(a, f"/admin/halls/{hid}/delete"))
post(a, "/admin/halls/new", name="Temp", rows="2", seats="2")
check("delete empty hall", "hall is deleted" in post(a, f"/admin/halls/{sql('SELECT max(hall_id) m FROM halls')['m']}/delete"))
check("delete film without sessions", "film is deleted" in post(a, f"/admin/films/{sql('SELECT movie_id m FROM movies WHERE title=%s', ('Later',))['m']}/delete"))
check("viewers list hides passwords", a.get("/admin/viewers").text.count("<tr>") == 13 and "scrypt" not in a.get("/admin/viewers").text)
