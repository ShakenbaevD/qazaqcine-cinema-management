"""Seat selection, booking, the viewer's own bookings and profile."""
import re

import psycopg
from flask import (Blueprint, abort, flash, g, redirect, render_template,
                   request, url_for)

from auth import login_required
from db import get_db, query, query_one
from stills import stills_for

bp = Blueprint("booking", __name__)

MAX_SEATS = 6


class BookingError(Exception):
    """A booking was refused. The text is shown to the viewer."""


def create_booking(user_id, screening_id, seat_id):
    """Book one seat with reserve_seat (05_procedures.sql).

    Its trigger checks that the user is a viewer and the session hasn't started.
    """
    return query_one("CALL reserve_seat(%s, %s, %s, NULL)",
                     (user_id, screening_id, seat_id))["p_booking_id"]


def session_started(screening_id):
    row = query_one("SELECT starts_at <= CURRENT_TIMESTAMP AS started FROM screenings "
                    "WHERE screening_id = %s", (screening_id,))
    return row is None or row["started"]


def book_seats(user_id, screening_id, seat_ids):
    """Book all seats in one transaction: either every seat is booked or none."""
    try:
        with get_db().transaction():
            # The same order for everyone, so two bookings never block each other.
            for seat_id in sorted(seat_ids):
                create_booking(user_id, screening_id, seat_id)
    except psycopg.errors.UniqueViolation:
        raise BookingError("Someone has just booked one of these seats. Please choose again.")
    except psycopg.errors.InsufficientPrivilege:
        raise BookingError("Only viewers can book seats.")
    except (psycopg.errors.CheckViolation, psycopg.errors.ForeignKeyViolation):
        # Both "session started" and "seat from another hall" are 23514.
        if session_started(screening_id):
            raise BookingError("This session has already started.")
        raise BookingError("This seat is not in the hall of this session.")


def change_status(user_id, booking_id, new_status):
    """Change a reserved booking to paid or cancelled using change_booking_status.

    On 'paid' its trigger issues the ticket. Returns False if not allowed.
    """
    try:
        with get_db().transaction():
            get_db().execute("CALL change_booking_status(%s, %s, %s)",
                             (user_id, booking_id, new_status))
    except (psycopg.errors.NoDataFound, psycopg.errors.CheckViolation):
        return False
    return True


@bp.route("/sessions/<int:screening_id>", methods=["GET", "POST"])
def seats(screening_id):
    show = query_one("""
        SELECT s.screening_id, s.starts_at, s.price_kzt, s.hall_id, h.name AS hall,
               s.starts_at <= CURRENT_TIMESTAMP AS started,
               m.movie_id, m.title, m.release_year, m.age_rating, m.poster_url
        FROM screenings s JOIN halls h USING (hall_id) JOIN movies m USING (movie_id)
        WHERE s.screening_id = %s""", (screening_id,))
    if show is None:
        abort(404)
    if show["started"]:
        flash("This session has already started. Please choose another one.", "error")
        return redirect(url_for("viewer.film", movie_id=show["movie_id"]))
    if request.method == "POST":
        return save_booking(screening_id)

    # LEFT JOIN keeps free seats: they have no active booking for this session.
    rows = query("""
        SELECT st.seat_id, st.row_no, st.seat_no,
               b.booking_id IS NOT NULL AS taken,
               b.user_id IS NOT DISTINCT FROM %s::int AND b.user_id IS NOT NULL AS mine
        FROM seats st
        LEFT JOIN bookings b ON b.seat_id = st.seat_id AND b.screening_id = %s
                            AND b.status IN ('reserved', 'paid')
        WHERE st.hall_id = %s
        ORDER BY st.row_no, st.seat_no""",
        (g.user["user_id"] if g.user else None, screening_id, show["hall_id"]))
    hall = {}
    for seat in rows:
        hall.setdefault(seat["row_no"], []).append(seat)
    columns = max((s["seat_no"] for s in rows), default=1)
    return render_template("seats.html", show=show, hall=hall, columns=columns, max_seats=MAX_SEATS,
                           stills=stills_for(show["title"], show["release_year"]))


@login_required
def save_booking(screening_id):
    if g.user["role"] == "admin":
        flash("Administrators don't book seats. Log in as a viewer to book.", "error")
        return redirect(url_for("booking.seats", screening_id=screening_id))
    seat_ids = {int(x) for x in request.form.getlist("seat") if re.fullmatch(r"[0-9]{1,9}", x)}
    back = redirect(url_for("booking.seats", screening_id=screening_id))
    if not 1 <= len(seat_ids) <= MAX_SEATS:
        flash(f"Choose from 1 to {MAX_SEATS} seats.", "error")
        return back
    try:
        book_seats(g.user["user_id"], screening_id, seat_ids)
    except BookingError as e:
        flash(str(e), "error")
        return back
    flash("Your seat is booked." if len(seat_ids) == 1 else f"Your {len(seat_ids)} seats are booked.", "success")
    return redirect(url_for("booking.my_bookings"))


@bp.get("/bookings")
@login_required
def my_bookings():
    if g.user["role"] == "admin":
        return redirect(url_for("admin.bookings"))
    rows = query("""
        SELECT b.booking_id, b.status, b.booked_at, s.screening_id, s.starts_at,
               s.starts_at > CURRENT_TIMESTAMP AS upcoming,
               coalesce(t.paid_kzt, s.price_kzt) AS price_kzt,
               h.name AS hall, st.row_no, st.seat_no,
               m.movie_id, m.title, m.release_year, m.poster_url
        FROM bookings b
        JOIN screenings s USING (screening_id)
        JOIN movies m USING (movie_id)
        JOIN seats st USING (seat_id)
        JOIN halls h ON h.hall_id = s.hall_id
        LEFT JOIN tickets t USING (booking_id)
        WHERE b.user_id = %s
        ORDER BY s.starts_at, st.row_no, st.seat_no""", (g.user["user_id"],))
    active = [r for r in rows if r["upcoming"] and r["status"] != "cancelled"]
    history = [r for r in reversed(rows) if not r["upcoming"] or r["status"] == "cancelled"]
    return render_template("my_bookings.html", active=active, history=history)


@bp.post("/bookings/<int:booking_id>/cancel")
@login_required
def cancel(booking_id):
    # The procedure only finds this viewer's own reserved bookings.
    if change_status(g.user["user_id"], booking_id, "cancelled"):
        flash("The booking is cancelled and the seat is free again.", "success")
    else:
        flash("This booking can't be cancelled.", "error")
    return redirect(url_for("booking.my_bookings"))


@bp.route("/profile", methods=["GET", "POST"])
@login_required
def profile():
    form = {"full_name": g.user["full_name"], "phone": g.user["phone"] or ""}
    errors = {}
    if request.method == "POST":
        form = {k: request.form.get(k, "").strip() for k in form}
        phone = re.sub(r"[\s()-]", "", form["phone"])
        if not form["full_name"]:
            errors["full_name"] = "Enter your name."
        if phone and not re.fullmatch(r"\+[0-9]{8,15}", phone):
            errors["phone"] = "Use the international format, for example +7 701 123 45 67."
        if not errors:
            try:
                get_db().execute("UPDATE users SET full_name = %s, phone = %s WHERE user_id = %s",
                                 (form["full_name"], phone or None, g.user["user_id"]))
            except psycopg.errors.UniqueViolation:
                errors["phone"] = "This phone is already registered."
            else:
                flash("Your profile is saved.", "success")
                return redirect(url_for("booking.profile"))
    return render_template("profile.html", form=form, errors=errors)
