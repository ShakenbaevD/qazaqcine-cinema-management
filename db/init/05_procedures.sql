-- 05. Процедуры бронирования, оплаты и отмены
-- Перед первым вызовом установите проверки и выдачу билетов из 06_triggers.sql.

BEGIN;

-- Процедура создаёт бронь. Время и статус «Забронировано» (reserved) задаются автоматически.
-- RETURNING передаёт номер созданной брони в выходной параметр p_booking_id.
-- От повторного бронирования защищает индекс one_active_seat из 03_views_indexes.sql.
CREATE OR REPLACE PROCEDURE public.reserve_seat(
    IN p_user_id integer,
    IN p_screening_id integer,
    IN p_seat_id integer,
    OUT p_booking_id integer
)
LANGUAGE plpgsql AS $$
BEGIN
    INSERT INTO public.bookings (user_id, screening_id, seat_id)
    VALUES (p_user_id, p_screening_id, p_seat_id)
    RETURNING booking_id INTO p_booking_id;
END;
$$;

-- Зритель может оплатить или отменить только свою бронь со статусом «Забронировано» (reserved).
-- Сервер приложения получает p_user_id из сессии вошедшего зрителя.
CREATE OR REPLACE PROCEDURE public.change_booking_status(
    IN p_user_id integer,
    IN p_booking_id integer,
    IN p_new_status text
)
LANGUAGE plpgsql AS $$
BEGIN
    IF p_new_status IS NULL OR p_new_status NOT IN ('paid', 'cancelled') THEN
        RAISE EXCEPTION 'Выберите оплату или отмену брони' USING ERRCODE = '23514';
    END IF;

    UPDATE public.bookings
    SET status = p_new_status
    WHERE booking_id = p_booking_id
      AND user_id = p_user_id
      AND status = 'reserved';

    -- FOUND сообщает, обновил ли UPDATE хотя бы одну строку.
    IF NOT FOUND THEN
        RAISE EXCEPTION 'У зрителя нет такой брони в ожидании оплаты'
            USING ERRCODE = 'P0002';
    END IF;
END;
$$;

COMMENT ON PROCEDURE public.reserve_seat(integer, integer, integer) IS 'Бронирование места';
COMMENT ON PROCEDURE public.change_booking_status(integer, integer, text) IS 'Оплата или отмена брони';

COMMIT;
