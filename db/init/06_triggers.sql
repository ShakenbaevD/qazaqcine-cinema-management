-- 06. Триггерные функции и триггеры
-- Выполните после 01–05. Существующие тестовые брони уже загружены.

BEGIN;

-- Проверяем, что место находится в зале сеанса. Отдельный hall_id в таблице bookings не нужен.
CREATE FUNCTION check_booking_hall() RETURNS trigger LANGUAGE plpgsql AS $$
BEGIN
    IF (SELECT hall_id FROM screenings WHERE screening_id = NEW.screening_id)
       <> (SELECT hall_id FROM seats WHERE seat_id = NEW.seat_id) THEN
        RAISE EXCEPTION 'Место относится к другому залу' USING ERRCODE = '23514';
    END IF;
    RETURN NEW;
END;
$$;
CREATE TRIGGER booking_hall BEFORE INSERT OR UPDATE OF screening_id, seat_id
ON bookings FOR EACH ROW EXECUTE FUNCTION check_booking_hall();

-- Для смены зала создаём новую запись места или сеанса.
CREATE FUNCTION keep_hall() RETURNS trigger LANGUAGE plpgsql AS $$
BEGIN
    IF NEW.hall_id <> OLD.hall_id THEN
        RAISE EXCEPTION 'Для другого зала создайте новую запись' USING ERRCODE = '23514';
    END IF;
    RETURN NEW;
END;
$$;
CREATE TRIGGER seat_hall BEFORE UPDATE OF hall_id ON seats
FOR EACH ROW EXECUTE FUNCTION keep_hall();
CREATE TRIGGER screening_hall BEFORE UPDATE OF hall_id ON screenings
FOR EACH ROW EXECUTE FUNCTION keep_hall();

-- При проверке брони триггер выдаёт билет, когда зритель оплачивает место.
-- NEW хранит новые значения строки, а OLD при обновлении хранит прежние.
-- Если проверка не пройдена, PostgreSQL отменяет операцию.
CREATE OR REPLACE FUNCTION public.enforce_booking_state()
RETURNS trigger
LANGUAGE plpgsql AS $$
DECLARE
    v_role text;
    v_start timestamptz;
    v_price numeric(10,2);
BEGIN
    IF TG_OP = 'INSERT' THEN
        IF NEW.status <> 'reserved' THEN
            RAISE EXCEPTION 'Новая бронь должна иметь статус «Забронировано»'
                USING ERRCODE = '23514';
        END IF;
        -- SELECT INTO записывает значение в переменную. FOR SHARE защищает строку
        -- от одновременного изменения до завершения транзакции.
        SELECT role INTO v_role FROM public.users
        WHERE user_id = NEW.user_id FOR SHARE;
        IF v_role <> 'viewer' THEN
            RAISE EXCEPTION 'Оформить бронь может только зритель'
                USING ERRCODE = '42501';
        END IF;
    ELSE
        IF NEW.user_id <> OLD.user_id OR NEW.seat_id <> OLD.seat_id
           OR NEW.screening_id <> OLD.screening_id OR NEW.booked_at <> OLD.booked_at THEN
            RAISE EXCEPTION 'Для смены зрителя, сеанса или места создайте новую бронь'
                USING ERRCODE = '23514';
        END IF;
        IF NEW.status = OLD.status THEN
            RETURN NEW;
        END IF;
        IF OLD.status <> 'reserved' OR NEW.status NOT IN ('paid', 'cancelled') THEN
            RAISE EXCEPTION 'Недопустимая смена статуса' USING ERRCODE = '23514';
        END IF;
    END IF;

    SELECT starts_at, price_kzt INTO v_start, v_price
    FROM public.screenings
    WHERE screening_id = NEW.screening_id FOR SHARE;

    -- Сверяем фактическое время, даже если транзакция началась раньше.
    IF v_start <= clock_timestamp() THEN
        RAISE EXCEPTION 'Сеанс уже начался' USING ERRCODE = '23514';
    END IF;
    IF NEW.booked_at >= v_start THEN
        RAISE EXCEPTION 'Время бронирования должно предшествовать показу'
            USING ERRCODE = '23514';
    END IF;

    IF NEW.status = 'paid' THEN
        INSERT INTO public.tickets (booking_id, issued_at, paid_kzt)
        VALUES (NEW.booking_id, clock_timestamp(), v_price);
    END IF;
    RETURN NEW;
END;
$$;

CREATE OR REPLACE TRIGGER booking_state
AFTER INSERT OR UPDATE ON public.bookings
FOR EACH ROW EXECUTE FUNCTION public.enforce_booking_state();

-- Билет относится к оплаченной брони и сохраняет цену на момент покупки.
CREATE OR REPLACE FUNCTION public.protect_ticket()
RETURNS trigger
LANGUAGE plpgsql AS $$
BEGIN
    IF TG_OP <> 'INSERT' THEN
        RAISE EXCEPTION 'Выданный билет нельзя менять или удалять'
            USING ERRCODE = '23514';
    END IF;
    IF NOT EXISTS (
        SELECT 1 FROM public.bookings
        WHERE booking_id = NEW.booking_id AND status = 'paid'
    ) THEN
        RAISE EXCEPTION 'Билет можно выдать только после оплаты'
            USING ERRCODE = '23514';
    END IF;
    RETURN NEW;
END;
$$;

CREATE OR REPLACE TRIGGER ticket_integrity
BEFORE INSERT OR UPDATE OR DELETE ON public.tickets
FOR EACH ROW EXECUTE FUNCTION public.protect_ticket();

COMMENT ON TRIGGER booking_hall ON bookings IS 'Проверка зала при бронировании';
COMMENT ON TRIGGER seat_hall ON seats IS 'Привязка места к залу';
COMMENT ON TRIGGER screening_hall ON screenings IS 'Привязка сеанса к залу';
COMMENT ON TRIGGER booking_state ON bookings IS 'Проверка статуса брони и выдача билета';
COMMENT ON TRIGGER ticket_integrity ON tickets IS 'Защита выданного билета';

COMMIT;
