-- 02. Тестовые данные для семи таблиц
-- Загрузите их до установки триггеров. После загрузки перейдите к 03_views_indexes.sql.

-- Запустите один раз на пустых таблицах. При ошибке выполните ROLLBACK перед повторной попыткой.
BEGIN;
SET LOCAL TIME ZONE 'Asia/Almaty';

-- Год, продолжительность и российская возрастная маркировка взяты из карточек Кинопоиска.
-- Для фильтра каждому фильму назначен один жанр. Ссылки на постеры пока пустые.
INSERT INTO movies (title, duration_min, genre, release_year, age_rating, description) VALUES
('Рататуй', 111, 'Анимация', 2007, '0+',
 'Крыс Реми помогает неопытному повару готовить в парижском ресторане.'),
('Тайна Коко', 105, 'Анимация', 2017, '12+',
 'Мигель хочет стать музыкантом и выясняет, почему его семья избегает музыки.'),
('Вверх', 96, 'Анимация', 2009, '0+',
 'Карл поднимает дом на воздушных шарах и обнаруживает на крыльце юного попутчика.'),
('Головоломка', 95, 'Анимация', 2015, '6+',
 'После переезда Райли её эмоциям приходится учиться работать вместе.'),
('Интерстеллар', 169, 'Фантастика', 2014, '18+',
 'Пилот Купер отправляется искать планету, на которой смогут жить люди.'),
('Начало', 148, 'Фантастика', 2010, '18+',
 'Команда Кобба строит многоуровневый сон, чтобы зародить идею в сознании наследника.'),
('Марсианин', 144, 'Фантастика', 2015, '18+',
 'Астронавт остаётся на Марсе один и пытается вырастить еду и связаться с Землёй.'),
('Один дома', 103, 'Комедия', 1990, '0+',
 'Семья Кевина улетает без него. Мальчику приходится самому присматривать за домом.'),
('Один дома 2: Затерянный в Нью-Йорке', 119, 'Комедия', 1992, '0+',
 'Перепутав рейсы, Кевин оказывается в Нью-Йорке и знакомится с городом.'),
('Зверополис', 108, 'Анимация', 2016, '6+',
 'Джуди Хопс и Ник Уайлд выясняют, куда пропадают жители Зверополиса.'),
('Душа', 106, 'Анимация', 2020, '6+',
 'Учитель музыки Джо помогает душе по имени 22 найти повод отправиться на Землю.'),
('Лука', 95, 'Анимация', 2021, '6+',
 'Два морских друга проводят лето в итальянском городке и мечтают о мотороллере.');

INSERT INTO halls (name) VALUES ('Алатау'), ('Каспий'), ('Жетысу');
INSERT INTO seats (hall_id, row_no, seat_no)
SELECT hall_id, r, n FROM halls
CROSS JOIN generate_series(1, 8) AS r
CROSS JOIN generate_series(1, 12) AS n
ORDER BY hall_id, r, n;

INSERT INTO users (full_name, email, phone)
SELECT person, 'viewer' || n || '@example.org',
       CASE WHEN n % 3 <> 0 THEN '+7700000' || lpad(n::text,4,'0') END
FROM unnest(ARRAY['Алия Ким','Тимур Омаров','Дана Садыкова','Арман Ли',
    'Аружан Исаева','Данияр Алиев','Мира Асанова','Максим Пак',
    'София Тен','Али Оспанов','Анна Климова','Аян Марат']) WITH ORDINALITY AS u(person,n)
ORDER BY n;
INSERT INTO users (full_name, email, role)
VALUES ('Администратор', 'admin@example.org', 'admin');

-- Расписание охватывает шесть прошлых дней, сегодня и ещё 14 дней. Для примера с LEFT JOIN фильм «Лука» оставлен без сеансов.
-- Порядок показа фильмов задают позиции в программе, независимо от номеров IDENTITY.
WITH programme(position, title, year) AS (
    VALUES (0, 'Рататуй', 2007), (1, 'Тайна Коко', 2017),
           (2, 'Вверх', 2009), (3, 'Головоломка', 2015),
           (4, 'Интерстеллар', 2014), (5, 'Начало', 2010),
           (6, 'Марсианин', 2015), (7, 'Один дома', 1990),
           (8, 'Один дома 2: Затерянный в Нью-Йорке', 1992),
           (9, 'Зверополис', 2016), (10, 'Душа', 2020)
), slots(slot, start_time, price) AS (
    VALUES (0, TIME '10:00', 1500), (1, TIME '12:30', 1700),
           (2, TIME '15:00', 2000), (3, TIME '18:00', 2400),
           (4, TIME '20:30', 2800)
)
INSERT INTO screenings (movie_id, hall_id, starts_at, price_kzt)
SELECT m.movie_id, h.hall_id, CURRENT_DATE + d + s.start_time, s.price
FROM generate_series(-6, 14) AS days(d)
CROSS JOIN slots s
JOIN programme p ON p.position = ((d + 6) * 5 + s.slot) % 11
JOIN movies m ON m.title = p.title AND m.release_year = p.year
JOIN halls h ON h.name = (ARRAY['Алатау','Каспий','Жетысу'])[1 + (d + 6 + s.slot) % 3]
ORDER BY d, s.slot;

-- На каждые семь сеансов приходится 1, 2, 3, 1, 2, 3 и 0 броней соответственно.
-- На шестом сеансе первый зритель отменяет бронь, а второй занимает то же место.
WITH shows AS (
    SELECT screening_id, hall_id, starts_at,
           row_number() OVER (ORDER BY starts_at) AS seq
    FROM screenings
), requests AS (
    SELECT s.*, attempt,
           CASE WHEN seq % 7 = 6 AND attempt = 2 THEN 1 ELSE attempt END AS seat_offset,
           CASE
               WHEN seq % 7 = 6 AND attempt = 1 THEN 'cancelled'
               WHEN seq % 7 = 6 AND attempt = 2 THEN 'paid'
               WHEN (seq + attempt) % 5 = 0 THEN 'cancelled'
               WHEN starts_at >= CURRENT_DATE + 1 AND (seq + attempt) % 3 = 0
                   THEN 'reserved'
               ELSE 'paid'
           END AS state
    FROM shows s
    CROSS JOIN LATERAL generate_series(1, 1 + (seq % 7 + 2) % 3) AS a(attempt)
    WHERE seq % 7 <> 0
)
INSERT INTO bookings (user_id, screening_id, seat_id, booked_at, status)
SELECT u.user_id, r.screening_id, st.seat_id,
       least(r.starts_at, CURRENT_TIMESTAMP)
           - (1 + r.seq % 9) * interval '1 day'
           - (4 - r.attempt) * interval '1 hour',
       r.state
FROM requests r
JOIN users u ON u.email = 'viewer' || (1 + (r.seq * 5 + r.attempt) % 12) || '@example.org'
JOIN seats st ON st.hall_id = r.hall_id AND st.row_no = 1 + r.seq % 8
             AND st.seat_no = 1 + (r.seq * 7 + r.seat_offset - 1) % 12
ORDER BY r.seq, r.attempt;

INSERT INTO tickets (booking_id, issued_at, paid_kzt)
SELECT booking_id, booked_at + interval '5 minutes', price_kzt
FROM bookings JOIN screenings USING (screening_id)
WHERE status = 'paid';
COMMIT;
