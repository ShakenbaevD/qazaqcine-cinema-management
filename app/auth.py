"""Registration, login, logout and role checks."""
import re
from functools import wraps
from urllib.parse import urlsplit

import psycopg
from flask import (Blueprint, abort, flash, g, redirect, render_template,
                   request, session, url_for)
from werkzeug.security import check_password_hash, generate_password_hash

from db import query_one

bp = Blueprint("auth", __name__)


def load_user():
    """The role is read from the database on every request, never from the browser."""
    if session.get("user_id"):
        g.user = query_one(
            "SELECT user_id, full_name, email, phone, role FROM users WHERE user_id = %s",
            (session["user_id"],))


def login_required(view):
    @wraps(view)
    def wrapped(*args, **kwargs):
        if g.user is None:
            flash("Please log in to continue.", "info")
            target = request.full_path.rstrip("?") if request.method == "GET" else None
            return redirect(url_for("auth.login", next=target))
        return view(*args, **kwargs)
    return wrapped


def admin_required(view):
    @wraps(view)
    @login_required
    def wrapped(*args, **kwargs):
        if g.user["role"] != "admin":
            abort(403)
        return view(*args, **kwargs)
    return wrapped


def safe_next(target):
    """Allow redirects only to pages of this site."""
    if target and target.startswith("/") and "\\" not in target:
        parts = urlsplit(target)
        if not parts.scheme and not parts.netloc:
            return target
    return None


def start_session(user_id):
    session.clear()
    session["user_id"] = user_id


@bp.route("/login", methods=["GET", "POST"])
def login():
    email = request.form.get("email", "").strip()
    if request.method == "POST":
        user = query_one(
            "SELECT user_id, role, password_hash FROM users WHERE lower(email) = lower(%s)",
            (email,))
        if (user and user["password_hash"]
                and check_password_hash(user["password_hash"], request.form.get("password", ""))):
            start_session(user["user_id"])
            home = "admin.bookings" if user["role"] == "admin" else "viewer.films"
            return redirect(safe_next(request.args.get("next")) or url_for(home))
        flash("Wrong email or password.", "error")
    return render_template("login.html", email=email)


@bp.route("/register", methods=["GET", "POST"])
def register():
    form = {k: request.form.get(k, "").strip() for k in ("full_name", "email", "phone")}
    errors = {}
    if request.method == "POST":
        password = request.form.get("password", "")
        phone = re.sub(r"[\s()-]", "", form["phone"])
        if not form["full_name"]:
            errors["full_name"] = "Enter your name."
        if not re.fullmatch(r"[^@\s]+@[^@\s]+\.[^@\s]+", form["email"]):
            errors["email"] = "Enter an email like name@example.com."
        if phone and not re.fullmatch(r"\+[0-9]{8,15}", phone):
            errors["phone"] = "Use the international format, for example +7 701 123 45 67."
        if len(password) < 8:
            errors["password"] = "Use at least 8 characters."
        if not errors:
            try:
                user = query_one(
                    """INSERT INTO users (full_name, email, phone, password_hash)
                       VALUES (%s, %s, %s, %s) RETURNING user_id""",
                    (form["full_name"], form["email"].lower(), phone or None,
                     generate_password_hash(password)))
            except psycopg.errors.UniqueViolation as e:
                field = "phone" if "phone" in (e.diag.constraint_name or "") else "email"
                errors[field] = f"This {field} is already registered."
            else:
                start_session(user["user_id"])
                flash("Your account is ready.", "success")
                return redirect(url_for("viewer.films"))
    return render_template("register.html", form=form, errors=errors)


@bp.post("/logout")
def logout():
    session.clear()
    flash("You have logged out.", "info")
    return redirect(url_for("viewer.films"))
