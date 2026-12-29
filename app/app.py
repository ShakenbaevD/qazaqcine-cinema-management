"""Cinema Management System. Run: python app.py"""
import os
import secrets

import click
import psycopg
from flask import Flask, abort, g, render_template, request, session, url_for
from werkzeug.security import generate_password_hash

import admin
import admin_catalog  # noqa: F401  adds films, halls and sessions to the admin section
import auth
import booking
import dashboard
import db
import viewer
from translations import english

ERRORS = {
    400: ("This form has expired", "Go back, reload the page and try again."),
    403: ("You don't have access to this page", "Only administrators can open it."),
    404: ("Page not found", "It may have been removed, or the address is wrong."),
    405: ("This page can't be opened directly", "Go back to the site and use the buttons there."),
    500: ("Something went wrong", "The error is on our side. Please try again."),
}

app = Flask(__name__)
app.config.update(SECRET_KEY=os.environ["SECRET_KEY"], SESSION_COOKIE_SAMESITE="Lax")
app.teardown_appcontext(db.close_db)
app.add_template_filter(english, "en")
for module in (auth, viewer, booking, admin, dashboard):
    app.register_blueprint(module.bp)


@app.before_request
def prepare_request():
    g.user = None
    if request.endpoint == "static":
        return
    # Every form carries a secret token, so other sites cannot submit forms for the user.
    if request.method == "POST":
        token = session.get("csrf", "")
        if not token or not secrets.compare_digest(token.encode(), request.form.get("csrf", "").encode()):
            abort(400)
    auth.load_user()


@app.context_processor
def template_helpers():
    def csrf_token():
        return session.setdefault("csrf", secrets.token_hex(16))

    def poster(url):
        """poster_url holds a web address or a file name from static/posters."""
        if url.startswith(("http://", "https://")):
            return url
        return url_for("static", filename="posters/" + url)

    return {"csrf_token": csrf_token, "poster": poster}


@app.template_filter("kzt")
def money(amount):
    return f"{amount:,.0f}".replace(",", " ") + " ₸"


@app.template_filter("day")
def short_day(moment):
    return f"{moment.day} {moment:%b}"


@app.errorhandler(psycopg.OperationalError)
def database_down(error):
    app.logger.error("Database error: %s", error)
    return render_template("error.html", title="The database is unavailable",
                           text="We can't load the schedule right now. Please try again in a minute."), 503


def show_error(error):
    title, text = ERRORS[error.code]
    return render_template("error.html", title=title, text=text), error.code


for code in ERRORS:
    app.register_error_handler(code, show_error)


@app.cli.command("set-password")
@click.argument("email")
@click.password_option()
def set_password(email, password):
    """Set a password by EMAIL. Use "all-viewers" for every viewer without one."""
    password_hash = generate_password_hash(password)
    if email == "all-viewers":
        cursor = db.get_db().execute(
            "UPDATE users SET password_hash = %s WHERE role = 'viewer' AND password_hash IS NULL",
            (password_hash,))
    else:
        cursor = db.get_db().execute(
            "UPDATE users SET password_hash = %s WHERE lower(email) = lower(%s)",
            (password_hash, email))
    click.echo(f"Accounts updated: {cursor.rowcount}")


if __name__ == "__main__":
    app.run(host=os.environ.get("BIND_HOST", "127.0.0.1"), port=int(os.getenv("PORT", "5000")))
