-- 07. Пример транзакции с точкой сохранения
-- Запустите после 01–06. Откройте новую вкладку редактора запросов без активной транзакции.

-- Запустите весь файл в pgAdmin и откройте вкладку «Сообщения».
-- SAVEPOINT отмечает точку, к которой вернётся транзакция после демонстрации.
BEGIN;
SAVEPOINT before_demo;

-- В переменных блока DO храним номера, которые PostgreSQL выдаёт при вставке строк.
DO $$
DECLARE
    viewer integer;
    hall integer;
    chair integer;
    movie integer;
    show_id integer;
    first_id integer;
    second_id integer;
    amount numeric;
    last_show timestamptz;
BEGIN
    SELECT MIN(user_id) INTO viewer FROM users WHERE role = 'viewer';
    SELECT MIN(movie_id) INTO movie FROM movies;
    SELECT seat_id, hall_id INTO chair, hall FROM seats ORDER BY seat_id LIMIT 1;

    -- Создаём показ позднее текущего времени и последнего сеанса в расписании.
    SELECT MAX(starts_at) INTO last_show FROM screenings;
    IF last_show IS NULL OR last_show < NOW() THEN
        last_show := NOW();
    END IF;
    INSERT INTO screenings (movie_id, hall_id, starts_at, price_kzt)
    VALUES (movie, hall, last_show + INTERVAL '7 days', 2100)
    RETURNING screening_id INTO show_id;

    -- 1. Зритель занимает свободное место.
    CALL public.reserve_seat(viewer, show_id, chair, first_id);
    RAISE NOTICE '1. Сеанс %, место %, бронь % создана', show_id, chair, first_id;

    -- 2. Проверяем, что попытка повторного бронирования нарушает уникальность.
    BEGIN
        CALL public.reserve_seat(viewer, show_id, chair, second_id);
        RAISE EXCEPTION 'Повторная бронь ошибочно разрешена';
    EXCEPTION WHEN unique_violation THEN
        RAISE NOTICE '2. Место уже занято (%)', SQLSTATE;
    END;

    -- 3. После отмены функция должна снова вернуть выбранное кресло.
    CALL public.change_booking_status(viewer, first_id, 'cancelled');
    IF NOT EXISTS (SELECT 1 FROM public.free_seats(show_id) WHERE seat_id = chair) THEN
        RAISE EXCEPTION 'После отмены место осталось занятым';
    END IF;
    RAISE NOTICE '3. После отмены место свободно';

    -- 4. Бронируем место заново, оплачиваем и проверяем выданный триггером билет.
    CALL public.reserve_seat(viewer, show_id, chair, second_id);
    CALL public.change_booking_status(viewer, second_id, 'paid');
    SELECT paid_kzt INTO amount FROM tickets WHERE booking_id = second_id;
    IF amount IS NULL OR amount <> 2100 THEN
        RAISE EXCEPTION 'Проверьте выдачу билета и его цену';
    END IF;
    RAISE NOTICE '4. Бронь % оплачена, билет на % тенге', second_id, amount;

    -- 5. Проверяем запрет бронирования после начала сеанса.
    SELECT MIN(starts_at) INTO last_show FROM screenings;
    IF last_show > NOW() THEN
        last_show := NOW();
    END IF;
    INSERT INTO screenings (movie_id, hall_id, starts_at, price_kzt)
    VALUES (movie, hall, last_show - INTERVAL '7 days', 2100)
    RETURNING screening_id INTO show_id;
    BEGIN
        CALL public.reserve_seat(viewer, show_id, chair, first_id);
        RAISE EXCEPTION 'Бронь на прошедший сеанс ошибочно разрешена';
    EXCEPTION WHEN check_violation THEN
        RAISE NOTICE '5. Бронь отклонена. % (%)', SQLERRM, SQLSTATE;
    END;
END;
$$;

-- Отменяем тестовые записи и завершаем транзакцию. В последовательностях ID возможны пропуски.
ROLLBACK TO SAVEPOINT before_demo;
COMMIT;

-- На исходных данных ожидаем 105 сеансов, 180 броней и 110 билетов.
SELECT (SELECT COUNT(*) FROM screenings) AS "Сеансы",
       (SELECT COUNT(*) FROM bookings) AS "Брони",
       (SELECT COUNT(*) FROM tickets) AS "Билеты";
