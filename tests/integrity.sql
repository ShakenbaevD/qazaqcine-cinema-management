-- Exercise the database directly, independently of the browser and Flask.
BEGIN;
DO $check$
DECLARE
    screening integer;
    chair integer;
    viewer integer;
    stranger integer;
    held integer;
    price numeric;
    spare integer;
    attempt integer;
BEGIN
    SELECT s.screening_id, s.price_kzt, f.seat_id
      INTO STRICT screening, price, chair
      FROM screenings s CROSS JOIN LATERAL free_seats(s.screening_id) f
     WHERE starts_at > now() + interval '1 day'
     ORDER BY starts_at, f.seat_id LIMIT 1;
    SELECT min(user_id), max(user_id) INTO viewer, stranger FROM users WHERE role = 'viewer';
    CALL reserve_seat(viewer, screening, chair, held);

    BEGIN
        CALL change_booking_status(stranger, held, 'cancelled');
        RAISE EXCEPTION 'Another viewer could cancel the booking';
    EXCEPTION WHEN no_data_found THEN NULL;
    END;

    SELECT min(seat_id) INTO spare FROM free_seats(screening);
    BEGIN
        CALL reserve_seat(stranger, screening, spare, attempt);
        CALL reserve_seat(stranger, screening, chair, attempt);
        RAISE EXCEPTION 'Active seat booked twice';
    EXCEPTION WHEN unique_violation THEN NULL;
    END;
    IF EXISTS (SELECT FROM bookings WHERE screening_id = screening
                AND status = 'reserved' AND seat_id = spare) THEN
        RAISE EXCEPTION 'Partial booking survived the conflict';
    END IF;

    CALL change_booking_status(viewer, held, 'paid');
    IF (SELECT paid_kzt FROM tickets WHERE booking_id = held) IS DISTINCT FROM price THEN
        RAISE EXCEPTION 'Payment did not produce a ticket at the screening price';
    END IF;
    BEGIN
        DELETE FROM tickets WHERE booking_id = held;
        RAISE EXCEPTION 'Issued ticket was deleted';
    EXCEPTION WHEN check_violation THEN NULL;
    END;

    IF EXISTS (SELECT FROM bookings b LEFT JOIN tickets t USING (booking_id)
               WHERE (b.status = 'paid') <> (t.booking_id IS NOT NULL)) THEN
        RAISE EXCEPTION 'Paid bookings and issued tickets disagree';
    END IF;
END $check$;
ROLLBACK;
