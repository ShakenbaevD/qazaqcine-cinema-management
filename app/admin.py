"""Admin section: bookings and viewers. Films, halls and sessions are in admin_catalog.py."""
from flask import Blueprint, abort, flash, redirect, render_template, request, url_for

import booking
from auth import admin_required
from db import like_pattern, query, query_one

bp = Blueprint("admin", __name__, url_prefix="/admin")
# Runs before every page of this section, so no admin page can be left open by mistake.
bp.before_request(admin_required(lambda: None))

PAGE_SIZE = 50
STATUSES = ("reserved", "paid", "cancelled")


@bp.get("/")
def index():
    return redirect(url_for("admin.bookings"))


@bp.get("/bookings")
def bookings():
    status = request.args.get("status", "")
    if status not in STATUSES:
        status = ""
    search = request.args.get("q", "").strip()
    page = max(request.args.get("page", 1, type=int), 1)
    rows = query("""
        SELECT b.booking_id, b.status, u.full_name, u.email, m.title,
               s.starts_at, h.name AS hall, st.row_no, st.seat_no,
               coalesce(t.paid_kzt, s.price_kzt) AS price_kzt
        FROM bookings b
        JOIN users u USING (user_id)
        JOIN screenings s USING (screening_id)
        JOIN movies m USING (movie_id)
        JOIN seats st USING (seat_id)
        JOIN halls h ON h.hall_id = s.hall_id
        LEFT JOIN tickets t USING (booking_id)
        WHERE (%(status)s::text = '' OR b.status = %(status)s::text)
          AND (u.full_name ILIKE %(pattern)s OR u.email ILIKE %(pattern)s
               OR b.booking_id::text = %(search)s)
        ORDER BY b.booked_at DESC, b.booking_id DESC
        LIMIT %(limit)s OFFSET %(offset)s""",
        {"status": status, "search": search, "pattern": like_pattern(search),
         "limit": PAGE_SIZE + 1, "offset": min((page - 1) * PAGE_SIZE, 10**9)})
    return render_template("admin/bookings.html", bookings=rows[:PAGE_SIZE], has_next=len(rows) > PAGE_SIZE,
                           page=page, status=status, search=search, statuses=STATUSES)


@bp.post("/bookings/<int:booking_id>/status")
def change_status(booking_id):
    """Only a reserved booking of a future session can change. Paid and cancelled are final.

    The change_booking_status procedure updates the booking. Its trigger issues a ticket on payment.
    """
    new_status = request.form.get("status")
    if new_status not in ("paid", "cancelled"):
        abort(400)
    owner = query_one("SELECT user_id FROM bookings WHERE booking_id = %s", (booking_id,))
    if owner and booking.change_status(owner["user_id"], booking_id, new_status):
        flash(f"Booking no. {booking_id} is now {new_status}.", "success")
    else:
        flash(f"Booking no. {booking_id} can't be changed. Only reserved bookings "
              "of sessions that haven't started can.", "error")
    return redirect(url_for("admin.bookings", status=request.args.get("status") or None,
                            q=request.args.get("q") or None, page=request.args.get("page", type=int)))


@bp.get("/viewers")
def viewers():
    search = request.args.get("q", "").strip()
    # LEFT JOIN keeps viewers who have never booked anything.
    rows = query("""
        SELECT u.user_id, u.full_name, u.email, u.phone,
               count(b.booking_id) FILTER (WHERE b.status <> 'cancelled') AS bookings,
               coalesce(sum(t.paid_kzt), 0) AS paid
        FROM users u
        LEFT JOIN bookings b USING (user_id)
        LEFT JOIN tickets t USING (booking_id)
        WHERE u.role = 'viewer' AND (u.full_name ILIKE %(p)s OR u.email ILIKE %(p)s)
        GROUP BY u.user_id
        ORDER BY u.full_name LIMIT 200""", {"p": like_pattern(search)})
    return render_template("admin/viewers.html", viewers=rows, search=search)
