SET TIME ZONE 'Asia/Almaty';

-- Five dashboard queries read directly from the public schema.
-- Передайте date_from и date_to как datetime.date, hall_id как int или None.
-- Считаем по дню начала сеанса в Алматы. Верхняя граница — полночь следующего дня.
-- Сначала выполните SET на том же подключении. Затем каждый блок отдельно через psycopg.
-- В pgAdmin параметры Python напрямую не работают.
--
-- Пример для сервера сайта (psycopg 3). Поместите SQL рядом с модулем Python.
-- Вызывайте функцию после проверки роли admin при открытии, смене фильтров и «Обновить».
-- Весь экран читает один снимок данных. Новый вызов видит уже подтверждённые брони.
--
-- from pathlib import Path
-- import psycopg
-- from psycopg.rows import dict_row
--
-- def load_dashboard(dsn, date_from, date_to, hall_id=None):
--     if date_from > date_to:
--         raise ValueError("Дата начала позже даты окончания")
--     params = dict(date_from=date_from, date_to=date_to, hall_id=hall_id)
--     sql = Path(__file__).with_name("12_dashboard.sql").read_text(encoding="utf-8-sig")
--     setup, *blocks = sql.split("\n-- name: ")
--     data = {}
--     with psycopg.connect(dsn, row_factory=dict_row) as conn:
--         conn.isolation_level = psycopg.IsolationLevel.REPEATABLE_READ
--         conn.read_only = True
--         conn.execute(setup)
--         for block in blocks:
--             name, query = block.split("\n", 1)
--             cur = conn.execute(query, params)
--             data[name] = cur.fetchone() if name == "kpi" else cur.fetchall()
--     return data
--
-- В обработчике страницы преобразуйте пустой выбор зала в None.
-- Если data["kpi"]["screenings_count"] == 0, покажите «За этот период сеансов нет».
-- При psycopg.Error покажите «Не удалось загрузить данные. Попробуйте обновить страницу».
-- Для графиков используйте числовые значения, для подписей дат подойдёт day.isoformat().

-- name: kpi
-- 1. Пять карточек за период. Каждое кресло учитывается в общей вместимости один раз за сеанс.
-- Бронь reserved занимает место сразу. Билет и выручка появляются только после оплаты.
WITH capacity AS (
    SELECT hall_id, COUNT(*) AS seats_count
    FROM public.seats
    GROUP BY hall_id
), per_show AS (
    SELECT s.screening_id, c.seats_count,
           COUNT(b.booking_id) FILTER (WHERE b.status IN ('reserved', 'paid')) AS occupied,
           COUNT(t.booking_id) AS sold,
           SUM(t.paid_kzt) AS revenue
    FROM public.screenings AS s
    LEFT JOIN capacity AS c ON c.hall_id = s.hall_id
    LEFT JOIN public.bookings AS b ON b.screening_id = s.screening_id
    LEFT JOIN public.tickets AS t ON t.booking_id = b.booking_id
    WHERE s.starts_at >= %(date_from)s::date
      AND s.starts_at < %(date_to)s::date + 1
      AND (%(hall_id)s::int IS NULL OR s.hall_id = %(hall_id)s::int)
    GROUP BY s.screening_id, c.seats_count
)
SELECT COALESCE(SUM(revenue), 0) AS revenue_kzt,
       COALESCE(SUM(sold), 0)::bigint AS tickets_sold,
       COUNT(*) AS screenings_count,
       COALESCE(ROUND(100.0 * SUM(occupied) / NULLIF(SUM(seats_count), 0), 2), 0) AS occupancy_pct,
       COALESCE(SUM(occupied), 0)::bigint AS occupied_seats
FROM per_show;

-- name: daily
-- 2. График по дням. Календарь сохраняет даты без сеансов с нулём мест и нулевой выручкой.
WITH calendar AS (
    SELECT %(date_from)s::date + n AS day
    FROM generate_series(0, %(date_to)s::date - %(date_from)s::date) AS days(n)
), daily_sales AS (
    SELECT s.starts_at::date AS day,
           COUNT(b.booking_id) FILTER (WHERE b.status IN ('reserved', 'paid')) AS occupied_seats,
           SUM(t.paid_kzt) AS revenue_kzt
    FROM public.screenings AS s
    LEFT JOIN public.bookings AS b ON b.screening_id = s.screening_id
    LEFT JOIN public.tickets AS t ON t.booking_id = b.booking_id
    WHERE s.starts_at >= %(date_from)s::date
      AND s.starts_at < %(date_to)s::date + 1
      AND (%(hall_id)s::int IS NULL OR s.hall_id = %(hall_id)s::int)
    GROUP BY s.starts_at::date
)
SELECT c.day, COALESCE(d.occupied_seats, 0) AS occupied_seats,
       COALESCE(d.revenue_kzt, 0) AS revenue_kzt
FROM calendar AS c
LEFT JOIN daily_sales AS d ON d.day = c.day
ORDER BY c.day;

-- name: movie_revenue
-- 3. График выручки по убыванию. Условия в ON сохраняют фильмы без показов и продаж.
SELECT m.movie_id, m.title, m.release_year,
       COALESCE(SUM(t.paid_kzt), 0) AS revenue_kzt
FROM public.movies AS m
LEFT JOIN public.screenings AS s
       ON s.movie_id = m.movie_id
      AND s.starts_at >= %(date_from)s::date
      AND s.starts_at < %(date_to)s::date + 1
      AND (%(hall_id)s::int IS NULL OR s.hall_id = %(hall_id)s::int)
LEFT JOIN public.bookings AS b ON b.screening_id = s.screening_id
LEFT JOIN public.tickets AS t ON t.booking_id = b.booking_id
GROUP BY m.movie_id, m.title, m.release_year
ORDER BY revenue_kzt DESC, m.title, m.release_year;

-- name: hall_occupancy
-- 4. График заполняемости залов. DISTINCT считает каждый сеанс один раз при нескольких бронях.
-- Фильтр по h.hall_id оставляет выбранный зал даже в день без показов.
WITH capacity AS (
    SELECT hall_id, COUNT(*) AS seats_count
    FROM public.seats
    GROUP BY hall_id
)
SELECT h.hall_id, h.name AS hall_name,
       COUNT(b.booking_id) AS occupied_seats,
       COALESCE(COUNT(DISTINCT s.screening_id) * c.seats_count, 0) AS total_capacity,
       COALESCE(ROUND(100.0 * COUNT(b.booking_id)
           / NULLIF(COUNT(DISTINCT s.screening_id) * c.seats_count, 0), 2), 0) AS occupancy_pct
FROM public.halls AS h
LEFT JOIN capacity AS c ON c.hall_id = h.hall_id
LEFT JOIN public.screenings AS s
       ON s.hall_id = h.hall_id
      AND s.starts_at >= %(date_from)s::date
      AND s.starts_at < %(date_to)s::date + 1
LEFT JOIN public.bookings AS b
       ON b.screening_id = s.screening_id AND b.status IN ('reserved', 'paid')
WHERE %(hall_id)s::int IS NULL OR h.hall_id = %(hall_id)s::int
GROUP BY h.hall_id, h.name, c.seats_count
ORDER BY h.hall_id;

-- name: movie_table
-- 5. Таблица по фильмам. Строка с is_total = true подводит общий итог по тем же фильтрам.
-- Итоговый процент равен доле занятых мест во всей вместимости выбранных сеансов.
WITH capacity AS (
    SELECT hall_id, COUNT(*) AS seats_count
    FROM public.seats
    GROUP BY hall_id
), per_show AS (
    SELECT s.screening_id, s.movie_id, c.seats_count,
           COUNT(b.booking_id) FILTER (WHERE b.status IN ('reserved', 'paid')) AS occupied,
           COUNT(t.booking_id) AS sold,
           SUM(t.paid_kzt) AS revenue
    FROM public.screenings AS s
    LEFT JOIN capacity AS c ON c.hall_id = s.hall_id
    LEFT JOIN public.bookings AS b ON b.screening_id = s.screening_id
    LEFT JOIN public.tickets AS t ON t.booking_id = b.booking_id
    WHERE s.starts_at >= %(date_from)s::date
      AND s.starts_at < %(date_to)s::date + 1
      AND (%(hall_id)s::int IS NULL OR s.hall_id = %(hall_id)s::int)
    GROUP BY s.screening_id, s.movie_id, c.seats_count
)
SELECT m.movie_id,
       CASE WHEN GROUPING(m.movie_id) = 1 THEN 'Итого' ELSE m.title END AS title,
       m.release_year,
       COUNT(p.screening_id) AS screenings_count,
       COALESCE(SUM(p.occupied), 0)::bigint AS occupied_seats,
       COALESCE(SUM(p.sold), 0)::bigint AS tickets_sold,
       COALESCE(SUM(p.revenue), 0) AS revenue_kzt,
       COALESCE(ROUND(100.0 * SUM(p.occupied) / NULLIF(SUM(p.seats_count), 0), 2), 0) AS occupancy_pct,
       GROUPING(m.movie_id) = 1 AS is_total
FROM public.movies AS m
LEFT JOIN per_show AS p ON p.movie_id = m.movie_id
GROUP BY GROUPING SETS ((m.movie_id, m.title, m.release_year), ())
ORDER BY is_total, revenue_kzt DESC, m.title, m.release_year;
