"""Admin section: adding, changing and deleting films, halls and sessions."""
from datetime import datetime
from decimal import Decimal, InvalidOperation

import psycopg
from flask import abort, flash, redirect, render_template, request, url_for

from admin import bp
from db import get_db, query, query_one

# The same lists as the CHECK rules in 01_schema.sql.
GENRES = ("Анимация", "Боевик", "Детектив", "Документальный", "Драма", "Комедия", "Мелодрама",
          "Приключения", "Семейный", "Триллер", "Ужасы", "Фантастика", "Фэнтези")
RATINGS = ("0+", "6+", "12+", "16+", "18+")


def form_values(*names):
    return {name: request.form.get(name, "").strip() for name in names}


def whole_number(text, low, high):
    """Return the number, or None if it is not a whole number in the range."""
    if text.isascii() and text.isdigit() and len(text) < 10 and low <= int(text) <= high:
        return int(text)
    return None


# ---------- Films ----------

@bp.get("/films")
def films():
    rows = query("""
        SELECT m.*, count(s.screening_id) FILTER (WHERE s.starts_at > CURRENT_TIMESTAMP) AS upcoming
        FROM movies m LEFT JOIN screenings s USING (movie_id)
        GROUP BY m.movie_id ORDER BY m.movie_id DESC""")
    return render_template("admin/films.html", films=rows)


def check_film(form, movie_id):
    errors = {}
    if not form["title"]:
        errors["title"] = "Enter the title."
    if form["genre"] not in GENRES:
        errors["genre"] = "Choose a genre."
    if form["age_rating"] and form["age_rating"] not in RATINGS:
        errors["age_rating"] = "Choose a rating from the list."
    if whole_number(form["duration_min"], 1, 600) is None:
        errors["duration_min"] = "Enter from 1 to 600 minutes."
    elif movie_id and query_one("""
            SELECT 1 FROM screenings a
            JOIN screenings b ON b.hall_id = a.hall_id AND b.starts_at > a.starts_at
            WHERE a.movie_id = %s AND a.starts_at > CURRENT_TIMESTAMP
              AND b.starts_at < a.starts_at + %s * interval '1 minute' LIMIT 1""",
            (movie_id, int(form["duration_min"]))):
        errors["duration_min"] = "With this length the film would overlap the next session in its hall."
    if whole_number(form["release_year"], 1888, 2100) is None:
        errors["release_year"] = "Enter a year from 1888 to 2100."
    return errors


@bp.route("/films/new", methods=["GET", "POST"])
@bp.route("/films/<int:movie_id>", methods=["GET", "POST"])
def edit_film(movie_id=None):
    fields = ("title", "genre", "duration_min", "release_year", "age_rating", "poster_url", "description")
    form, errors = dict.fromkeys(fields, ""), {}
    if movie_id:
        film = query_one("SELECT * FROM movies WHERE movie_id = %s", (movie_id,)) or abort(404)
        form = {name: film[name] or "" for name in fields}
    if request.method == "POST":
        form = form_values(*fields)
        errors = check_film(form, movie_id)
        if not errors:
            values = {name: form[name] or None for name in fields} | {"id": movie_id}
            try:
                if movie_id:
                    get_db().execute("""
                        UPDATE movies SET title = %(title)s, genre = %(genre)s,
                            duration_min = %(duration_min)s, release_year = %(release_year)s,
                            age_rating = %(age_rating)s, poster_url = %(poster_url)s,
                            description = %(description)s
                        WHERE movie_id = %(id)s""", values)
                else:
                    get_db().execute("""
                        INSERT INTO movies (title, genre, duration_min, release_year,
                                            age_rating, poster_url, description)
                        VALUES (%(title)s, %(genre)s, %(duration_min)s, %(release_year)s,
                                %(age_rating)s, %(poster_url)s, %(description)s)""", values)
            except psycopg.errors.UniqueViolation:
                errors["title"] = "There is already a film with this title and year."
            else:
                flash("The film is saved.", "success")
                return redirect(url_for("admin.films"))
    return render_template("admin/film_form.html", form=form, errors=errors, movie_id=movie_id,
                           genres=GENRES, ratings=RATINGS)


@bp.post("/films/<int:movie_id>/delete")
def delete_film(movie_id):
    try:
        get_db().execute("DELETE FROM movies WHERE movie_id = %s", (movie_id,))
        flash("The film is deleted.", "success")
    except psycopg.errors.ForeignKeyViolation:
        flash("This film has sessions, so it can't be deleted.", "error")
    return redirect(url_for("admin.films"))


# ---------- Halls ----------

@bp.get("/halls")
def halls():
    rows = query("""
        SELECT h.hall_id, h.name,
               (SELECT count(*) FROM seats st WHERE st.hall_id = h.hall_id) AS seats,
               (SELECT count(DISTINCT row_no) FROM seats st WHERE st.hall_id = h.hall_id) AS rows,
               (SELECT count(*) FROM screenings s
                WHERE s.hall_id = h.hall_id AND s.starts_at > CURRENT_TIMESTAMP) AS upcoming
        FROM halls h ORDER BY h.hall_id""")
    return render_template("admin/halls.html", halls=rows)


@bp.route("/halls/new", methods=["GET", "POST"])
@bp.route("/halls/<int:hall_id>", methods=["GET", "POST"])
def edit_hall(hall_id=None):
    """A new hall gets its seats at once. Later only the name can change,
    because bookings refer to the seats."""
    form, errors = {"name": "", "rows": "8", "seats": "12"}, {}
    if hall_id:
        form = query_one("SELECT name FROM halls WHERE hall_id = %s", (hall_id,)) or abort(404)
    if request.method == "POST":
        form = form_values("name", "rows", "seats")
        if not form["name"]:
            errors["name"] = "Enter the name."
        if not hall_id:
            if whole_number(form["rows"], 1, 30) is None:
                errors["rows"] = "Enter from 1 to 30 rows."
            if whole_number(form["seats"], 1, 30) is None:
                errors["seats"] = "Enter from 1 to 30 seats."
        if not errors:
            try:
                if hall_id:
                    get_db().execute("UPDATE halls SET name = %s WHERE hall_id = %s", (form["name"], hall_id))
                else:
                    with get_db().transaction():
                        new = query_one("INSERT INTO halls (name) VALUES (%s) RETURNING hall_id", (form["name"],))
                        get_db().execute("""
                            INSERT INTO seats (hall_id, row_no, seat_no)
                            SELECT %s, r, n
                            FROM generate_series(1, %s) AS r CROSS JOIN generate_series(1, %s) AS n
                            ORDER BY r, n""", (new["hall_id"], int(form["rows"]), int(form["seats"])))
            except psycopg.errors.UniqueViolation:
                errors["name"] = "There is already a hall with this name."
            else:
                flash("The hall is saved.", "success")
                return redirect(url_for("admin.halls"))
    return render_template("admin/hall_form.html", form=form, errors=errors, hall_id=hall_id)


@bp.post("/halls/<int:hall_id>/delete")
def delete_hall(hall_id):
    try:
        with get_db().transaction():
            get_db().execute("DELETE FROM seats WHERE hall_id = %s", (hall_id,))
            get_db().execute("DELETE FROM halls WHERE hall_id = %s", (hall_id,))
        flash("The hall is deleted.", "success")
    except psycopg.errors.ForeignKeyViolation:
        flash("This hall has sessions, so it can't be deleted.", "error")
    return redirect(url_for("admin.halls"))


# ---------- Sessions ----------

@bp.get("/sessions")
def sessions():
    past = request.args.get("show") == "past"
    rows = query("""
        SELECT s.screening_id, s.starts_at, s.price_kzt, m.title, h.name AS hall,
               (SELECT count(*) FROM seats st WHERE st.hall_id = s.hall_id) AS seats,
               (SELECT count(*) FROM bookings b WHERE b.screening_id = s.screening_id
                                                  AND b.status IN ('reserved', 'paid')) AS taken
        FROM screenings s JOIN movies m USING (movie_id) JOIN halls h USING (hall_id)
        WHERE (s.starts_at <= CURRENT_TIMESTAMP) = %s
        ORDER BY s.starts_at LIMIT 300""", (past,))
    return render_template("admin/sessions.html", sessions=rows[::-1] if past else rows, past=past)


def parse_session(form, errors):
    """Check the fields one by one. Return clean values."""
    values = {"movie_id": whole_number(form["movie_id"], 1, 10**9),
              "hall_id": whole_number(form["hall_id"], 1, 10**9), "starts_at": None, "price": None}
    if values["movie_id"] is None:
        errors["movie_id"] = "Choose a film."
    if values["hall_id"] is None:
        errors["hall_id"] = "Choose a hall."
    try:
        values["starts_at"] = datetime.strptime(form["starts_at"], "%Y-%m-%dT%H:%M")
    except ValueError:
        errors["starts_at"] = "Choose the date and time."
    try:
        price = Decimal(form["price"])
        if not price.is_finite() or not 0 <= price <= 1_000_000:
            raise InvalidOperation
        values["price"] = round(price, 2)
    except InvalidOperation:
        errors["price"] = "Enter a price from 0 to 1 000 000."
    return values


def check_schedule(values, screening_id, errors):
    """Rules that depend on the film and on other sessions in the hall."""
    # The lock makes other admins wait, so two overlapping sessions can't be saved at once.
    if not query_one("SELECT 1 FROM halls WHERE hall_id = %s FOR UPDATE", (values["hall_id"],)):
        errors["hall_id"] = "Choose a hall."
        return
    if not query_one("SELECT 1 FROM seats WHERE hall_id = %s LIMIT 1", (values["hall_id"],)):
        errors["hall_id"] = "This hall has no seats."
    film = query_one("SELECT duration_min, release_year FROM movies WHERE movie_id = %s", (values["movie_id"],))
    if not film:
        errors["movie_id"] = "Choose a film."
        return
    if query_one("SELECT %s::timestamptz <= CURRENT_TIMESTAMP AS past", (values["starts_at"],))["past"]:
        errors["starts_at"] = "Choose a time in the future."
    elif values["starts_at"].year < film["release_year"]:
        errors["starts_at"] = f"This film comes out in {film['release_year']}."
    other = query_one("""
        SELECT s.starts_at, s.starts_at + m.duration_min * interval '1 minute' AS ends_at
        FROM screenings s JOIN movies m USING (movie_id)
        WHERE s.hall_id = %(hall_id)s AND s.screening_id IS DISTINCT FROM %(id)s::int
          AND s.starts_at < %(starts_at)s::timestamptz + %(duration)s * interval '1 minute'
          AND s.starts_at + m.duration_min * interval '1 minute' > %(starts_at)s::timestamptz
        ORDER BY s.starts_at LIMIT 1""", values | {"id": screening_id, "duration": film["duration_min"]})
    if other and "starts_at" not in errors:
        errors["starts_at"] = (f"The hall is busy from {other['starts_at']:%H:%M} "
                               f"to {other['ends_at']:%H:%M} on that day.")


@bp.route("/sessions/new", methods=["GET", "POST"])
@bp.route("/sessions/<int:screening_id>", methods=["GET", "POST"])
def edit_session(screening_id=None):
    form, errors, old, booked = dict.fromkeys(("movie_id", "hall_id", "starts_at", "price"), ""), {}, None, False
    if screening_id:
        old = query_one("""SELECT *, starts_at <= CURRENT_TIMESTAMP AS started
                           FROM screenings WHERE screening_id = %s""", (screening_id,)) or abort(404)
        if old["started"]:
            flash("This session has already started, so it can't be changed.", "error")
            return redirect(url_for("admin.sessions"))
        booked = query_one("""SELECT 1 FROM bookings WHERE screening_id = %s
                              AND status IN ('reserved', 'paid') LIMIT 1""", (screening_id,)) is not None
        form = {"movie_id": str(old["movie_id"]), "hall_id": str(old["hall_id"]),
                "starts_at": f"{old['starts_at']:%Y-%m-%dT%H:%M}", "price": f"{old['price_kzt']:f}".removesuffix(".00")}
    if request.method == "POST":
        sent = form_values("movie_id", "hall_id", "starts_at", "price")
        if old:
            # The hall of a session never changes. The film is fixed once seats are booked.
            sent["hall_id"] = form["hall_id"]
            if booked:
                sent["movie_id"] = form["movie_id"]
        form = sent
        values = parse_session(form, errors)
        if not errors:
            with get_db().transaction():
                check_schedule(values, screening_id, errors)
                if not errors and old:
                    get_db().execute("""
                        UPDATE screenings SET movie_id = %(movie_id)s, starts_at = %(starts_at)s::timestamptz,
                               price_kzt = %(price)s
                        WHERE screening_id = %(id)s""", values | {"id": screening_id})
                elif not errors:
                    get_db().execute("""
                        INSERT INTO screenings (movie_id, hall_id, starts_at, price_kzt)
                        VALUES (%(movie_id)s, %(hall_id)s, %(starts_at)s::timestamptz, %(price)s)""", values)
        if not errors:
            flash("The session is saved.", "success")
            return redirect(url_for("admin.sessions"))
    return render_template("admin/session_form.html", form=form, errors=errors, screening_id=screening_id,
                           booked=booked, films=query("SELECT movie_id, title, release_year FROM movies ORDER BY title"),
                           halls=query("SELECT hall_id, name FROM halls ORDER BY hall_id"))


@bp.post("/sessions/<int:screening_id>/delete")
def delete_session(screening_id):
    try:
        get_db().execute("DELETE FROM screenings WHERE screening_id = %s", (screening_id,))
        flash("The session is deleted.", "success")
    except psycopg.errors.ForeignKeyViolation:
        flash("This session has bookings in its history, so it can't be deleted.", "error")
    return redirect(url_for("admin.sessions"))
