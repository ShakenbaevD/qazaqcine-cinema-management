SET TIME ZONE 'Asia/Almaty';

-- Система управления кинотеатром. Русская база данных, PostgreSQL 17 и 18.
-- Откройте в pgAdmin базу с залами «Алатау», «Каспий», «Жетысу» и русскими названиями фильмов.
-- Выполните SET в этой вкладке. Для просмотра результата выделите один запрос целиком
-- от WITH или SELECT до точки с запятой и нажмите F5. Запросы только читают данные.
-- Состав работы
--   №1–10     Базовые запросы
--   №11–18    Соединения таблиц и агрегатные функции
--   №19–23    Аналитика с подзапросами и CTE
--   №24–30    Расширенная группировка, промежуточные и общие итоги
-- В №1, 3, 4 и 8 показаны будущие сеансы. Результат зависит от времени запуска.
-- День продажи в №22 определяется выдачей билета. В №25, 27 и 28 важна дата начала сеанса.

-- Базовые запросы

-- 1. Когда пройдут пять ближайших показов фильма «Один дома»?
-- Название и год определяют фильм. Отбираем будущие сеансы по времени.
SELECT s.screening_id AS "Сеанс", s.starts_at AS "Начало", s.price_kzt AS "Цена, тенге"
FROM screenings s JOIN movies m USING (movie_id)
WHERE m.title = 'Один дома' AND m.release_year = 1990
  AND s.starts_at > CURRENT_TIMESTAMP
ORDER BY s.starts_at, s.screening_id LIMIT 5;

-- 2. Какие комедии или мультфильмы длятся до 105 минут?
-- Общий предел длительности применяется к обоим жанрам.
SELECT title AS "Фильм", duration_min AS "Длительность, мин"
FROM movies
WHERE (genre = 'Комедия' OR genre = 'Анимация')
  AND duration_min <= 105
ORDER BY duration_min, release_year;

-- 3. Какие пять ближайших сеансов стоят от 1700 до 2000 тенге?
-- BETWEEN включает обе границы диапазона.
SELECT screening_id AS "Сеанс", starts_at AS "Начало", price_kzt AS "Цена, тенге"
FROM screenings
WHERE price_kzt BETWEEN 1700 AND 2000
  AND starts_at > CURRENT_TIMESTAMP
ORDER BY starts_at, screening_id LIMIT 5;

-- 4. Какие места заняты Алией Ким на ближайших сеансах?
-- Находим зрителя по почте. IN учитывает бронь и оплату.
SELECT b.booking_id AS "Бронь", b.screening_id AS "Сеанс", b.seat_id AS "Код места",
       CASE b.status WHEN 'paid' THEN 'Оплачено' WHEN 'reserved' THEN 'Забронировано'
                     ELSE 'Отменено' END AS "Статус"
FROM bookings b JOIN users u USING (user_id)
JOIN screenings s USING (screening_id)
WHERE u.email = 'viewer1@example.org'
  AND b.status IN ('reserved','paid') AND s.starts_at > CURRENT_TIMESTAMP
ORDER BY s.starts_at, b.booking_id LIMIT 5;

-- 5. Какие фильмы содержат «Один дома» в названии?
-- ILIKE ищет фразу в любой части названия. Регистр зависит от локали базы.
SELECT title AS "Фильм", release_year AS "Год выпуска"
FROM movies
WHERE title ILIKE '%Один дома%'
ORDER BY release_year;

-- 6. У каких зрителей отсутствует телефон?
-- IS NULL находит незаполненные номера среди зрителей.
SELECT user_id AS "Код зрителя", full_name AS "Имя и фамилия"
FROM users
WHERE role = 'viewer' AND phone IS NULL
ORDER BY user_id;

-- 7. Кто из зрителей с телефоном попадает на вторую страницу?
-- IS NOT NULL исключает пропуски. OFFSET пропускает первые три строки.
SELECT user_id AS "Код зрителя", full_name AS "Имя и фамилия", phone AS "Телефон"
FROM users
WHERE phone IS NOT NULL AND role = 'viewer'
ORDER BY user_id LIMIT 3 OFFSET 3;

-- 8. Сколько стоят два места на ближайшие показы в зале «Каспий»?
-- Умножаем цену одного места на два для каждого показа.
SELECT s.screening_id AS "Сеанс", s.price_kzt AS "Одно место, тенге",
       s.price_kzt * 2 AS "Два места, тенге"
FROM screenings s JOIN halls h USING (hall_id)
WHERE h.name = 'Каспий' AND s.starts_at > CURRENT_TIMESTAMP
ORDER BY s.starts_at, s.screening_id LIMIT 5;

-- 9. Как показать Тимуру Омарову статусы пяти последних броней?
-- CASE переводит статусы на русский язык. Сначала идут новые брони.
SELECT b.booking_id AS "Бронь", CASE b.status
    WHEN 'paid' THEN 'Оплачено'
    WHEN 'reserved' THEN 'Забронировано'
    ELSE 'Отменено' END AS "Статус"
FROM bookings b JOIN users u USING (user_id)
WHERE u.email = 'viewer2@example.org'
ORDER BY b.booked_at DESC, b.booking_id DESC LIMIT 5;

-- 10. Какие три билета принесли больше всего выручки?
-- Сортируем по фактической оплате. При равной цене берём меньший номер.
SELECT booking_id AS "Бронь", paid_kzt AS "Сумма, тенге"
FROM tickets
ORDER BY paid_kzt DESC, booking_id LIMIT 3;

-- Соединения таблиц и агрегатные функции

-- 11. Во сколько закончатся первые пять сеансов фильмов длительностью от двух часов?
-- INNER JOIN связывает сеанс с фильмом. Прибавляем длительность к началу показа.
-- TO_CHAR выводит дату и местное время начала и окончания.
SELECT s.screening_id AS "Сеанс", m.title AS "Фильм", m.age_rating AS "Возраст",
       TO_CHAR(s.starts_at, 'DD.MM HH24:MI') AS "Начало",
       TO_CHAR(s.starts_at + m.duration_min * INTERVAL '1 minute',
               'DD.MM HH24:MI') AS "Окончание"
FROM screenings s
INNER JOIN movies m ON m.movie_id = s.movie_id
WHERE m.duration_min >= 120
ORDER BY s.starts_at, s.screening_id
LIMIT 5;

-- 12. Какие фильмы ещё не включены в расписание?
-- LEFT JOIN сохраняет весь каталог. У фильма без показов номер сеанса равен NULL.
SELECT m.movie_id AS "Код фильма", m.title AS "Фильм",
       m.release_year AS "Год выпуска", m.age_rating AS "Возраст"
FROM movies m
LEFT JOIN screenings s ON s.movie_id = m.movie_id
WHERE s.screening_id IS NULL
ORDER BY m.movie_id;

-- 13. У каких пяти зрителей больше всего отмен?
-- Условие в ON сохраняет и зрителей без отмен. COUNT считает только найденные брони.
-- LOWER приводит адрес электронной почты к нижнему регистру.
SELECT u.full_name AS "Зритель", LOWER(u.email) AS "Почта",
       COUNT(b.booking_id) AS "Отмены"
FROM bookings b
RIGHT JOIN users u ON u.user_id = b.user_id AND b.status = 'cancelled'
WHERE u.role = 'viewer'
GROUP BY u.user_id, u.full_name, u.email
ORDER BY "Отмены" DESC, u.user_id
LIMIT 5;

-- 14. Чем различался репертуар залов «Алатау» и «Каспий» за первые четыре дня расписания?
-- Считаем показы каждого фильма. В исходной русской базе «Алатау» имеет код 1, «Каспий» — 2.
-- FULL OUTER JOIN сохраняет фильмы, которые шли только в одном из этих залов.
WITH shows AS (
    SELECT s.movie_id, s.hall_id, COUNT(*) AS total
    FROM screenings s
    WHERE DATE(s.starts_at) < (
        SELECT MIN(DATE(starts_at)) + 4 FROM screenings
    )
    GROUP BY s.movie_id, s.hall_id
)
SELECT m.title AS "Фильм", COALESCE(a.total, 0) AS "Алатау",
       COALESCE(c.total, 0) AS "Каспий"
FROM (SELECT * FROM shows WHERE hall_id = 1) a
FULL OUTER JOIN (SELECT * FROM shows WHERE hall_id = 2) c
    USING (movie_id)
JOIN movies m USING (movie_id)
ORDER BY m.movie_id;

-- 15. Сколько показов было в каждом зале за каждый из первых двух дней расписания?
-- CROSS JOIN составляет пары дат и залов. COUNT по ключу сеанса даёт ноль при отсутствии показов.
WITH days AS (
    SELECT DISTINCT DATE(starts_at) AS show_day
    FROM screenings
    ORDER BY show_day
    LIMIT 2
)
SELECT d.show_day AS "Дата", h.name AS "Зал", COUNT(s.screening_id) AS "Сеансы"
FROM halls h CROSS JOIN days d
LEFT JOIN screenings s ON s.hall_id = h.hall_id
                     AND DATE(s.starts_at) = d.show_day
GROUP BY d.show_day, h.hall_id, h.name
ORDER BY d.show_day, h.hall_id;

-- 16. Какие пять фильмов лидируют по выручке среди фильмов с десятью и более продажами?
-- COUNT(*) считает билеты, COUNT(DISTINCT ...) — разных покупателей.
-- HAVING проверяет число билетов каждого фильма после группировки.
SELECT m.title AS "Фильм", COUNT(*) AS "Продано билетов",
       COUNT(DISTINCT b.user_id) AS "Покупатели",
       SUM(t.paid_kzt) AS "Выручка, тенге"
FROM movies m
JOIN screenings s USING (movie_id)
JOIN bookings b USING (screening_id)
JOIN tickets t USING (booking_id)
GROUP BY m.movie_id, m.title
HAVING COUNT(*) >= 10
ORDER BY "Выручка, тенге" DESC, m.movie_id
LIMIT 5;

-- 17. Сколько в каждом зале оплаченных, ожидающих оплаты и отменённых броней?
-- Для каждого статуса CASE возвращает единицу при совпадении, а SUM складывает единицы.
SELECT h.name AS "Зал",
       SUM(CASE WHEN b.status = 'paid' THEN 1 ELSE 0 END) AS "Оплачено",
       SUM(CASE WHEN b.status = 'reserved' THEN 1 ELSE 0 END) AS "Ожидают оплаты",
       SUM(CASE WHEN b.status = 'cancelled' THEN 1 ELSE 0 END) AS "Отменено"
FROM halls h
LEFT JOIN screenings s USING (hall_id)
LEFT JOIN bookings b USING (screening_id)
GROUP BY h.hall_id, h.name
ORDER BY h.hall_id;

-- 18. Как различаются минимальная, средняя и максимальная цены вечерних сеансов по залам?
-- EXTRACT выделяет час начала сеанса. Вечер начинается в 18:00 по времени Алматы.
SELECT h.name AS "Зал", MIN(s.price_kzt) AS "Минимум, тенге",
       ROUND(AVG(s.price_kzt), 2) AS "Средняя цена, тенге",
       MAX(s.price_kzt) AS "Максимум, тенге"
FROM screenings s
JOIN halls h USING (hall_id)
WHERE EXTRACT(HOUR FROM s.starts_at) >= 18
GROUP BY h.hall_id, h.name
ORDER BY h.hall_id;

-- Аналитика с подзапросами и CTE

-- 19. Какие пять сеансов со стоимостью выше средней в своём зале идут первыми?
-- Для каждого сеанса связанный подзапрос находит среднюю цену по тому же залу.
SELECT s.screening_id AS "Сеанс", h.name AS "Зал", m.title AS "Фильм",
       s.price_kzt AS "Цена, тенге", TO_CHAR(s.starts_at, 'DD.MM HH24:MI') AS "Начало"
FROM screenings s
JOIN halls h USING (hall_id)
JOIN movies m USING (movie_id)
WHERE s.price_kzt > (
    SELECT AVG(other.price_kzt)
    FROM screenings other
    WHERE other.hall_id = s.hall_id
)
ORDER BY s.starts_at, s.screening_id
LIMIT 5;

-- 20. На каком сеансе каждого зала занято больше всего мест?
-- В demand считаем активные брони. При равенстве выбираем более ранний сеанс.
-- Залы без активных броней в этот рейтинг не входят.
WITH demand AS (
    SELECT s.hall_id, s.screening_id, s.starts_at, COUNT(*) AS occupied
    FROM screenings s JOIN bookings b USING (screening_id)
    WHERE b.status IN ('reserved', 'paid')
    GROUP BY s.hall_id, s.screening_id, s.starts_at
)
SELECT h.name AS "Зал", d.screening_id AS "Сеанс", d.occupied AS "Занято мест"
FROM demand d JOIN halls h USING (hall_id)
WHERE d.screening_id = (
    SELECT x.screening_id
    FROM demand x
    WHERE x.hall_id = d.hall_id
    ORDER BY x.occupied DESC, x.starts_at, x.screening_id
    LIMIT 1
)
ORDER BY d.hall_id;

-- 21. У кого из зрителей есть и оплаченный билет, и бронь в ожидании оплаты?
-- INTERSECT оставляет коды зрителей, которые присутствуют в обеих выборках.
SELECT user_id AS "Код зрителя", full_name AS "Зритель", LOWER(email) AS "Почта"
FROM users
WHERE role = 'viewer' AND user_id IN (
    SELECT b.user_id
    FROM bookings b JOIN tickets t USING (booking_id)
    WHERE b.status = 'paid'
    INTERSECT
    SELECT user_id FROM bookings WHERE status = 'reserved'
)
ORDER BY user_id;

-- 22. Как менялась выручка в первые семь дней с продажами?
-- Здесь группируем по дате выдачи билета. Сравниваем с предыдущим днём, когда были продажи.
-- Для первого дня разница равна NULL, так как сравнивать пока не с чем.
WITH daily AS (
    SELECT DATE(issued_at) AS sale_day, SUM(paid_kzt) AS revenue_kzt
    FROM tickets
    GROUP BY DATE(issued_at)
)
SELECT d.sale_day AS "Дата продажи", d.revenue_kzt AS "Выручка, тенге",
       d.revenue_kzt - (
           SELECT p.revenue_kzt FROM daily p
           WHERE p.sale_day < d.sale_day
           ORDER BY p.sale_day DESC LIMIT 1
       ) AS "Изменение, тенге"
FROM daily d
ORDER BY d.sale_day
LIMIT 7;

-- 23. Какие места на одном сеансе имеют и отменённую, и действующую бронь?
-- EXISTS ищет отмену по паре «сеанс и место». CONCAT объединяет номера ряда и кресла.
SELECT b.screening_id AS "Сеанс", h.name AS "Зал",
       CONCAT(p.row_no, ' / ', p.seat_no) AS "Ряд / место",
       b.booking_id AS "Бронь",
       CASE b.status WHEN 'paid' THEN 'Оплачено' WHEN 'reserved' THEN 'Забронировано' END AS "Статус"
FROM bookings b
JOIN seats p USING (seat_id)
JOIN halls h USING (hall_id)
WHERE b.status IN ('reserved', 'paid')
  AND EXISTS (
      SELECT 1 FROM bookings old
      WHERE old.screening_id = b.screening_id
        AND old.seat_id = b.seat_id
        AND old.status = 'cancelled'
  )
ORDER BY b.screening_id, b.seat_id
LIMIT 5;

-- Расширенная группировка

-- GROUPING(поле) = 1 означает, что поле свёрнуто для подсчёта итога.
-- GROUPING(a, b) = 3 означает, что свёрнуты оба поля. Так находим общий итог.
-- Контрольные результаты в комментариях относятся к исходной загрузке команды.

-- 24. Сколько билетов продали и какую выручку получили по каждому фильму в каждом зале?
-- ROLLUP выводит фильмы внутри зала, итог зала и общий итог кинотеатра.
-- Все пары зал–фильм сохраняются, даже если в расписании нет такого показа.
SELECT CASE WHEN GROUPING(h.name) = 1 THEN 'Все залы' ELSE h.name END AS "Зал",
       CASE WHEN GROUPING(h.name) = 1 THEN 'Итого'
            WHEN GROUPING(m.movie_id) = 1 THEN 'Все фильмы'
            ELSE CONCAT(m.title, ' (', m.release_year, ')') END AS "Фильм",
       COUNT(t.booking_id) AS "Продано билетов",
       COALESCE(SUM(t.paid_kzt), 0) AS "Выручка, тенге"
FROM public.halls AS h
CROSS JOIN public.movies AS m
LEFT JOIN public.screenings AS s ON s.hall_id = h.hall_id AND s.movie_id = m.movie_id
LEFT JOIN public.bookings AS b ON b.screening_id = s.screening_id
LEFT JOIN public.tickets AS t ON t.booking_id = b.booking_id
GROUP BY ROLLUP (h.name, (m.movie_id, m.title, m.release_year))
ORDER BY GROUPING(h.name), h.name, GROUPING(m.movie_id), "Выручка, тенге" DESC, m.movie_id;
-- В «Жетысу» продано 36 билетов на 75 800 ₸. По всем залам — 110 билетов на 225 400 ₸.

-- 25. В какие дни недели каждый зал приносит больше выручки?
-- CUBE показывает пары день–зал, итоги по дням, отдельно по залам и общий итог.
-- Номера дней совпадают с ISODOW. Понедельник имеет номер 1, воскресенье — 7.
WITH weekdays(day_no, day_name) AS (
    VALUES (1, 'Пн'), (2, 'Вт'), (3, 'Ср'), (4, 'Чт'), (5, 'Пт'), (6, 'Сб'), (7, 'Вс')
)
SELECT CASE WHEN GROUPING(d.day_no) = 1 THEN 'Все дни' ELSE d.day_name END AS "День недели",
       CASE WHEN GROUPING(d.day_no, h.name) = 3 THEN 'Итого'
            WHEN GROUPING(h.name) = 1 THEN 'Все залы'
            ELSE h.name END AS "Зал",
       COUNT(DISTINCT s.screening_id) AS "Сеансы",
       COUNT(t.booking_id) AS "Продано билетов",
       COALESCE(SUM(t.paid_kzt), 0) AS "Выручка, тенге"
FROM weekdays AS d
CROSS JOIN public.halls AS h
LEFT JOIN public.screenings AS s
       ON s.hall_id = h.hall_id AND EXTRACT(ISODOW FROM s.starts_at) = d.day_no
LEFT JOIN public.bookings AS b ON b.screening_id = s.screening_id
LEFT JOIN public.tickets AS t ON t.booking_id = b.booking_id
GROUP BY CUBE ((d.day_no, d.day_name), h.name)
ORDER BY GROUPING(d.day_no), d.day_no, GROUPING(h.name), h.name;
-- По всем дням недели вместе — 105 показов, 110 билетов и 225 400 ₸.

-- 26. Какие жанры и возрастные категории собрали больше занятых мест?
-- GROUPING SETS показывает жанр и возрастную категорию, итог каждого жанра и общий итог.
-- UPPER выводит жанр заглавными буквами. У фильма без маркировки отдельная подпись.
SELECT CASE WHEN GROUPING(m.genre) = 1 THEN 'Итого'
            ELSE UPPER(m.genre COLLATE "pg_c_utf8") END AS "Жанр",
       CASE WHEN GROUPING(m.age_rating) = 1 THEN 'Все категории'
            ELSE COALESCE(m.age_rating, 'Без маркировки') END AS "Возраст",
       COUNT(DISTINCT m.movie_id) AS "Фильмы",
       COUNT(DISTINCT s.screening_id) AS "Сеансы",
       COUNT(b.booking_id) FILTER (WHERE b.status IN ('reserved', 'paid')) AS "Занято мест"
FROM public.movies AS m
LEFT JOIN public.screenings AS s ON s.movie_id = m.movie_id
LEFT JOIN public.bookings AS b ON b.screening_id = s.screening_id
GROUP BY GROUPING SETS ((m.genre, m.age_rating), (m.genre), ())
ORDER BY GROUPING(m.genre), m.genre, GROUPING(m.age_rating), m.age_rating;
-- На анимацию приходится 76 из 135 занятых мест, на фантастику 36, на комедии 23.

-- 27. Когда выше заполняемость в будни и выходные — утром, днём или вечером?
-- CUBE даёт итог по каждому типу дня, итог по каждому времени суток и общий итог.
-- Вместимость учитываем ровно один раз за сеанс. На каждом уровне делим занятые места на общее число мест.
WITH capacity AS (
    SELECT hall_id, COUNT(*) AS seats_count
    FROM public.seats
    GROUP BY hall_id
), per_show AS (
    SELECT s.screening_id,
           CASE WHEN EXTRACT(ISODOW FROM s.starts_at) <= 5 THEN 'Будни'
                ELSE 'Выходные' END AS day_type,
           CASE WHEN s.starts_at::time < TIME '12:00' THEN 'Утро'
                WHEN s.starts_at::time < TIME '18:00' THEN 'День'
                ELSE 'Вечер' END AS period_name,
           c.seats_count,
           COUNT(b.booking_id) AS occupied
    FROM public.screenings AS s
    LEFT JOIN capacity AS c ON c.hall_id = s.hall_id
    LEFT JOIN public.bookings AS b
           ON b.screening_id = s.screening_id AND b.status IN ('reserved', 'paid')
    GROUP BY s.screening_id, s.starts_at, c.seats_count
)
SELECT CASE WHEN GROUPING(day_type) = 1 THEN 'Все дни' ELSE day_type END AS "Тип дня",
       CASE WHEN GROUPING(day_type, period_name) = 3 THEN 'Итого'
            WHEN GROUPING(period_name) = 1 THEN 'Весь день'
            ELSE period_name END AS "Время суток",
       COUNT(*) AS "Сеансы",
       COALESCE(SUM(occupied), 0) AS "Занято мест",
       COALESCE(SUM(seats_count), 0) AS "Всего мест",
       COALESCE(ROUND(100.0 * SUM(occupied) / NULLIF(SUM(seats_count), 0), 2), 0) AS "Заполняемость, %"
FROM per_show
GROUP BY CUBE (day_type, period_name)
ORDER BY GROUPING(day_type), day_type, GROUPING(period_name),
         CASE period_name WHEN 'Утро' THEN 1 WHEN 'День' THEN 2 ELSE 3 END;
-- За 105 сеансов занято 135 мест из 10 080 возможных. Заполняемость равна 1,34 %.

-- 28. Сколько броней отменили по датам сеансов и какую долю составляют отмены?
-- ROLLUP показывает дни, итог каждой недели с понедельника и общий итог расписания.
-- Отмены входят в общее число оформленных броней для расчёта доли отмен.
WITH shows AS (
    SELECT screening_id, DATE_TRUNC('week', starts_at)::date AS week_start,
           starts_at::date AS show_day
    FROM public.screenings
)
SELECT CASE WHEN GROUPING(s.week_start) = 1 THEN 'Все недели'
            ELSE TO_CHAR(s.week_start, 'DD.MM.YYYY') END AS "Начало недели",
       CASE WHEN GROUPING(s.week_start) = 1 THEN 'Итого'
            WHEN GROUPING(s.show_day) = 1 THEN 'Итого за неделю'
            ELSE TO_CHAR(s.show_day, 'DD.MM.YYYY') END AS "Дата сеанса",
       COUNT(b.booking_id) AS "Всего броней",
       COUNT(b.booking_id) FILTER (WHERE b.status = 'cancelled') AS "Отменено",
       COALESCE(ROUND(100.0 * COUNT(b.booking_id) FILTER (WHERE b.status = 'cancelled')
           / NULLIF(COUNT(b.booking_id), 0), 2), 0) AS "Доля отмен, %"
FROM shows AS s
LEFT JOIN public.bookings AS b ON b.screening_id = s.screening_id
GROUP BY ROLLUP (s.week_start, s.show_day)
ORDER BY GROUPING(s.week_start), s.week_start, GROUPING(s.show_day), s.show_day;
-- Зрители отменили 45 из 180 оформленных броней (25 %).

-- 29. Какие ряды зрители выбирают чаще и сколько мест в них уже оплатили?
-- GROUPING SETS показывает ряд в зале, итоги каждого зала, каждого ряда по всем залам и общий итог.
-- Считаем выбор места на каждом сеансе. Повторное бронирование после отмены учитывается один раз.
SELECT CASE WHEN GROUPING(h.name) = 1 THEN 'Все залы' ELSE h.name END AS "Зал",
       CASE WHEN GROUPING(h.name, st.row_no) = 3 THEN 'Итого'
            WHEN GROUPING(st.row_no) = 1 THEN 'Все ряды'
            WHEN st.row_no IS NULL THEN 'Нет кресел'
            ELSE CONCAT('Ряд ', st.row_no) END AS "Ряд",
       COUNT(b.booking_id) AS "Занято мест",
       COUNT(b.booking_id) FILTER (WHERE b.status = 'paid') AS "Оплачено мест"
FROM public.halls AS h
LEFT JOIN public.seats AS st ON st.hall_id = h.hall_id
LEFT JOIN public.bookings AS b ON b.seat_id = st.seat_id AND b.status IN ('reserved', 'paid')
GROUP BY GROUPING SETS ((h.name, st.row_no), (h.name), (st.row_no), ())
ORDER BY GROUPING(h.name), h.name, GROUPING(st.row_no), st.row_no;
-- Первый ряд выбрали 20 раз и оплатили 17 мест. По всем рядам занято 135 мест.

-- 30. По каким ценам в каждом зале чаще встречаются показы без проданных билетов?
-- ROLLUP выводит каждую цену, итог зала и общий итог. Среди сеансов без продаж отдельно считаем
-- показы с неоплаченными бронями и полностью свободные показы. Цена нужна только для группировки.
WITH per_show AS (
    SELECT s.screening_id, s.hall_id, s.price_kzt,
           COUNT(t.booking_id) AS sold,
           COUNT(b.booking_id) FILTER (WHERE b.status IN ('reserved', 'paid')) AS occupied
    FROM public.screenings AS s
    LEFT JOIN public.bookings AS b ON b.screening_id = s.screening_id
    LEFT JOIN public.tickets AS t ON t.booking_id = b.booking_id
    GROUP BY s.screening_id, s.hall_id, s.price_kzt
)
SELECT CASE WHEN GROUPING(h.name) = 1 THEN 'Все залы' ELSE h.name END AS "Зал",
       CASE WHEN GROUPING(h.name) = 1 THEN 'Итого'
            WHEN GROUPING(p.price_kzt) = 1 THEN 'Все цены'
            ELSE COALESCE(p.price_kzt::text, 'Нет сеансов') END AS "Цена, тенге",
       COUNT(p.screening_id) AS "Сеансы",
       COUNT(*) FILTER (WHERE p.sold = 0) AS "Без продаж",
       COUNT(*) FILTER (WHERE p.sold = 0 AND p.occupied > 0) AS "Только брони",
       COUNT(*) FILTER (WHERE p.occupied = 0) AS "Без занятых мест"
FROM public.halls AS h
LEFT JOIN per_show AS p ON p.hall_id = h.hall_id
GROUP BY ROLLUP (h.name, p.price_kzt)
ORDER BY GROUPING(h.name), h.name, GROUPING(p.price_kzt), p.price_kzt;
-- Показов без продаж — 28. У 7 есть неоплаченные брони, ещё 21 показ полностью свободен.
