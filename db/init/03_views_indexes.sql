-- 03. Индексы и представления
-- Eight explicit indexes and three views for analytical reports.
-- Представления читают текущее состояние базы, поэтому новые брони учитываются сразу.
-- Просмотр отчёта: SELECT * FROM v_cinema_movie_ranking; и т. д.

BEGIN;

-- При проверке названий фильмов, залов и адресов почты регистр не учитывается.
CREATE UNIQUE INDEX movies_title_year_ci ON movies (lower(btrim(title)), release_year);
CREATE UNIQUE INDEX halls_name_ci ON halls (lower(btrim(name)));
CREATE UNIQUE INDEX users_email_ci ON users (lower(email));

-- На одно место в рамках сеанса допускается только одна активная бронь.
CREATE UNIQUE INDEX one_active_seat ON bookings (screening_id, seat_id)
    WHERE status IN ('reserved','paid');

-- Индексы по внешним ключам ускоряют соединения. Индексы bookings включают и отменённые брони.
CREATE INDEX bookings_user_id_idx ON bookings (user_id);
CREATE INDEX bookings_seat_id_idx ON bookings (seat_id);
CREATE INDEX bookings_screening_id_idx ON bookings (screening_id);
CREATE INDEX screenings_movie_id_idx ON screenings (movie_id);

-- Аналитические отчёты (представления)

-- Отчёт 1. Какие фильмы лидируют по выручке и насколько заполнены их сеансы?
-- Сначала считаем места в каждом зале, затем собираем одну строку на сеанс.
-- Это позволяет суммировать вместимость без повторов, даже если куплено много билетов.
CREATE OR REPLACE VIEW public.v_cinema_movie_ranking AS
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
    GROUP BY s.screening_id, s.movie_id, c.seats_count
)
SELECT DENSE_RANK() OVER (ORDER BY COALESCE(SUM(p.revenue), 0) DESC) AS revenue_rank,
       m.movie_id, m.title, m.release_year,
       COUNT(p.screening_id) AS screenings_count,
       COALESCE(SUM(p.occupied), 0)::bigint AS occupied_seats,
       COALESCE(SUM(p.sold), 0)::bigint AS tickets_sold,
       COALESCE(SUM(p.revenue), 0) AS revenue_kzt,
       COALESCE(ROUND(100.0 * SUM(p.occupied) / NULLIF(SUM(p.seats_count), 0), 2), 0) AS occupancy_pct
FROM public.movies AS m
LEFT JOIN per_show AS p ON p.movie_id = m.movie_id
GROUP BY m.movie_id, m.title, m.release_year;

-- Вывод по исходным данным. «Рататуй» лидирует по выручке (26 200 ₸ за 12 билетов).
-- У «Тайны Коко» самая высокая заполняемость (1,56 %), хотя выручка ниже (21 200 ₸).

-- Отчёт 2. В какое время зрители чаще занимают места в каждом зале?
-- Для каждого зала оставляем утро, день и вечер, даже если в это время показов нет.
-- Явный часовой пояс сохраняет границы периодов при чтении VIEW из другой сессии.
CREATE OR REPLACE VIEW public.v_cinema_hall_load AS
WITH periods(period_no, period_name) AS (
    VALUES (1, 'Утро'), (2, 'День'), (3, 'Вечер')
), capacity AS (
    SELECT hall_id, COUNT(*) AS seats_count
    FROM public.seats
    GROUP BY hall_id
), shows AS (
    SELECT screening_id, hall_id,
           CASE
               WHEN (starts_at AT TIME ZONE 'Asia/Almaty')::time < TIME '12:00' THEN 1
               WHEN (starts_at AT TIME ZONE 'Asia/Almaty')::time < TIME '18:00' THEN 2
               ELSE 3
           END AS period_no
    FROM public.screenings
)
SELECT h.hall_id, h.name AS hall_name, p.period_no, p.period_name,
       COUNT(DISTINCT s.screening_id) AS screenings_count,
       COUNT(b.booking_id) AS occupied_seats,
       COALESCE(COUNT(DISTINCT s.screening_id) * c.seats_count, 0) AS total_capacity,
       COALESCE(ROUND(100.0 * COUNT(b.booking_id)
           / NULLIF(COUNT(DISTINCT s.screening_id) * c.seats_count, 0), 2), 0) AS occupancy_pct
FROM public.halls AS h
CROSS JOIN periods AS p
LEFT JOIN capacity AS c ON c.hall_id = h.hall_id
LEFT JOIN shows AS s ON s.hall_id = h.hall_id AND s.period_no = p.period_no
LEFT JOIN public.bookings AS b
       ON b.screening_id = s.screening_id AND b.status IN ('reserved', 'paid')
GROUP BY h.hall_id, h.name, p.period_no, p.period_name, c.seats_count;

-- Вывод по исходным данным. Во всех трёх залах утром занято 11 мест за 7 показов (1,64 %).
-- Днём и вечером в каждом периоде занято по 17 мест за 14 показов (1,26 %). Утро загружено плотнее.

-- Отчёт 3. Кто чаще бронирует билеты и какую долю броней отменяет каждый зритель?
-- В знаменателе все попытки брони, включая отмены. Администраторы исключены.
CREATE OR REPLACE VIEW public.v_cinema_viewer_activity AS
SELECT u.user_id, u.full_name,
       COUNT(b.booking_id) AS bookings_count,
       COUNT(b.booking_id) FILTER (WHERE b.status = 'reserved') AS reserved_count,
       COUNT(t.booking_id) AS tickets_sold,
       COUNT(b.booking_id) FILTER (WHERE b.status = 'cancelled') AS cancelled_count,
       COALESCE(ROUND(100.0 * COUNT(b.booking_id) FILTER (WHERE b.status = 'cancelled')
           / NULLIF(COUNT(b.booking_id), 0), 2), 0) AS cancellation_pct,
       COALESCE(SUM(t.paid_kzt), 0) AS revenue_kzt
FROM public.users AS u
LEFT JOIN public.bookings AS b ON b.user_id = u.user_id
LEFT JOIN public.tickets AS t ON t.booking_id = b.booking_id
WHERE u.role = 'viewer'
GROUP BY u.user_id, u.full_name;

-- Вывод по исходным данным. Четыре зрителя сделали по 16 броней. Самая высокая доля отмен
-- у Аяна Марата (5 из 14, или 35,71 %). По всем зрителям отменено 45 из 180 броней (25 %).

COMMIT;
