-- 01. Таблицы, ключи и ограничения
-- Выполните один раз в новой пустой базе PostgreSQL. Затем запустите 02_test_data.sql.

BEGIN;

-- Фильмы
CREATE TABLE movies (
    movie_id integer GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    title text NOT NULL CHECK (btrim(title) <> ''),
    duration_min integer NOT NULL CHECK (duration_min BETWEEN 1 AND 600),
    genre text NOT NULL CHECK (genre IN (
        'Анимация', 'Боевик', 'Детектив', 'Документальный', 'Драма',
        'Комедия', 'Мелодрама', 'Приключения', 'Семейный', 'Триллер',
        'Ужасы', 'Фантастика', 'Фэнтези'
    )),
    release_year integer NOT NULL CHECK (release_year BETWEEN 1888 AND 2100),
    poster_url text,
    description text,
    age_rating text CHECK (age_rating IN ('0+', '6+', '12+', '16+', '18+')),
    UNIQUE (title, release_year)
);

-- Залы
CREATE TABLE halls (
    hall_id integer GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    name text NOT NULL UNIQUE CHECK (btrim(name) <> '')
);

-- Места в залах
CREATE TABLE seats (
    seat_id integer GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    hall_id integer NOT NULL REFERENCES halls,
    row_no integer NOT NULL CHECK (row_no > 0),
    seat_no integer NOT NULL CHECK (seat_no > 0),
    UNIQUE (hall_id, row_no, seat_no)
);

-- Сеансы
CREATE TABLE screenings (
    screening_id integer GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    movie_id integer NOT NULL REFERENCES movies,
    hall_id integer NOT NULL REFERENCES halls,
    starts_at timestamptz NOT NULL CHECK (isfinite(starts_at)),
    price_kzt numeric(10,2) NOT NULL CHECK (price_kzt >= 0 AND price_kzt <> 'NaN'::numeric),
    UNIQUE (hall_id, starts_at)
);

-- Пользователи
CREATE TABLE users (
    user_id integer GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    full_name text NOT NULL CHECK (btrim(full_name) <> ''),
    email text NOT NULL UNIQUE CHECK (email LIKE '%_@_%._%'),
    role text NOT NULL DEFAULT 'viewer' CHECK (role IN ('viewer','admin'))
);

ALTER TABLE users ADD COLUMN phone text UNIQUE
    CHECK (phone ~ '^[+][0-9]{8,15}$');
-- Для входа по паролю приложение должно задать его хеш.
ALTER TABLE users ADD COLUMN password_hash text
    CHECK (btrim(password_hash) <> '');

-- Бронирования
CREATE TABLE bookings (
    booking_id integer GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    user_id integer NOT NULL REFERENCES users,
    screening_id integer NOT NULL REFERENCES screenings,
    seat_id integer NOT NULL REFERENCES seats,
    booked_at timestamptz NOT NULL DEFAULT CURRENT_TIMESTAMP,
    status text NOT NULL DEFAULT 'reserved'
        CHECK (status IN ('reserved','paid','cancelled'))
);

-- Билеты
CREATE TABLE tickets (
    booking_id integer PRIMARY KEY REFERENCES bookings,
    issued_at timestamptz NOT NULL DEFAULT CURRENT_TIMESTAMP,
    paid_kzt numeric(10,2) NOT NULL CHECK (paid_kzt >= 0 AND paid_kzt <> 'NaN'::numeric)
);

-- Подписи к таблицам и полям для просмотра в pgAdmin.
COMMENT ON TABLE movies IS 'Фильмы';
COMMENT ON COLUMN movies.movie_id IS 'Код фильма';
COMMENT ON COLUMN movies.title IS 'Название фильма';
COMMENT ON COLUMN movies.duration_min IS 'Длительность в минутах';
COMMENT ON COLUMN movies.genre IS 'Жанр';
COMMENT ON COLUMN movies.release_year IS 'Год выпуска';
COMMENT ON COLUMN movies.poster_url IS 'Ссылка на постер';
COMMENT ON COLUMN movies.description IS 'Описание';
COMMENT ON COLUMN movies.age_rating IS 'Возрастное ограничение';

COMMENT ON TABLE halls IS 'Залы';
COMMENT ON COLUMN halls.hall_id IS 'Код зала';
COMMENT ON COLUMN halls.name IS 'Название зала';

COMMENT ON TABLE seats IS 'Места в залах';
COMMENT ON COLUMN seats.seat_id IS 'Код места';
COMMENT ON COLUMN seats.hall_id IS 'Код зала';
COMMENT ON COLUMN seats.row_no IS 'Ряд';
COMMENT ON COLUMN seats.seat_no IS 'Место в ряду';

COMMENT ON TABLE screenings IS 'Сеансы';
COMMENT ON COLUMN screenings.screening_id IS 'Номер сеанса';
COMMENT ON COLUMN screenings.movie_id IS 'Код фильма';
COMMENT ON COLUMN screenings.hall_id IS 'Код зала';
COMMENT ON COLUMN screenings.starts_at IS 'Начало сеанса';
COMMENT ON COLUMN screenings.price_kzt IS 'Цена билета в тенге';

COMMENT ON TABLE users IS 'Пользователи';
COMMENT ON COLUMN users.user_id IS 'Код пользователя';
COMMENT ON COLUMN users.full_name IS 'Имя и фамилия';
COMMENT ON COLUMN users.email IS 'Электронная почта';
COMMENT ON COLUMN users.role IS 'Роль пользователя';
COMMENT ON COLUMN users.phone IS 'Телефон';
COMMENT ON COLUMN users.password_hash IS 'Хеш пароля';

COMMENT ON TABLE bookings IS 'Бронирования';
COMMENT ON COLUMN bookings.booking_id IS 'Номер брони';
COMMENT ON COLUMN bookings.user_id IS 'Код зрителя';
COMMENT ON COLUMN bookings.screening_id IS 'Номер сеанса';
COMMENT ON COLUMN bookings.seat_id IS 'Код места';
COMMENT ON COLUMN bookings.booked_at IS 'Время бронирования';
COMMENT ON COLUMN bookings.status IS 'Статус брони';

COMMENT ON TABLE tickets IS 'Билеты';
COMMENT ON COLUMN tickets.booking_id IS 'Номер оплаченной брони';
COMMENT ON COLUMN tickets.issued_at IS 'Время выдачи билета';
COMMENT ON COLUMN tickets.paid_kzt IS 'Сумма оплаты в тенге';

COMMIT;
