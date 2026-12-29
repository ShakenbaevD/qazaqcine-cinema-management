"""Pages for viewers: film list and film page."""
from datetime import date

from flask import Blueprint, abort, render_template, request

from db import like_pattern, query, query_one
from translations import titles_matching

bp = Blueprint("viewer", __name__)


def parse_date(text):
    try:
        return date.fromisoformat(text or "")
    except ValueError:
        return None


@bp.get("/")
def films():
    day = parse_date(request.args.get("date"))
    genre = request.args.get("genre", "")
    search = request.args.get("q", "").strip()

    days = query("""
        SELECT DISTINCT starts_at::date AS day FROM screenings
        WHERE starts_at > CURRENT_TIMESTAMP ORDER BY day LIMIT 15""")
    genres = query("""
        SELECT DISTINCT genre FROM movies JOIN screenings USING (movie_id)
        WHERE starts_at > CURRENT_TIMESTAMP ORDER BY genre""")
    movies = query("""
        SELECT m.movie_id, m.title, m.genre, m.duration_min, m.release_year,
               m.age_rating, m.poster_url, m.description,
               (array_agg(s.screening_id ORDER BY s.starts_at))[1] AS next_id,
               min(s.price_kzt) AS price_from,
               (array_agg(s.starts_at ORDER BY s.starts_at))[1:3] AS next_shows
        FROM movies m JOIN screenings s USING (movie_id)
        WHERE s.starts_at > CURRENT_TIMESTAMP
          AND (%(day)s::date IS NULL OR s.starts_at::date = %(day)s::date)
          AND (%(genre)s::text = '' OR m.genre = %(genre)s::text)
          AND (m.title ILIKE %(pattern)s OR m.title = ANY(%(titles)s::text[]))
        GROUP BY m.movie_id
        ORDER BY min(s.starts_at)""",
        {"day": day, "genre": genre, "pattern": like_pattern(search),
         "titles": titles_matching(search)})
    return render_template("films.html", days=days, genres=genres, movies=movies,
                           day=day, genre=genre, search=search)


@bp.get("/films/<int:movie_id>")
def film(movie_id):
    movie = query_one("SELECT * FROM movies WHERE movie_id = %s", (movie_id,))
    if movie is None:
        abort(404)
    shows = query("""
        SELECT s.screening_id, s.starts_at, s.price_kzt, h.name AS hall,
               (SELECT count(*) FROM free_seats(s.screening_id)) AS free_seats
        FROM screenings s JOIN halls h USING (hall_id)
        WHERE s.movie_id = %s AND s.starts_at > CURRENT_TIMESTAMP
        ORDER BY s.starts_at""", (movie_id,))
    return render_template("film.html", movie=movie, shows=shows)
