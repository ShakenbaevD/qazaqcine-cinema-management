-- 04. Функция поиска свободных мест
-- После создания функции выполните 05_procedures.sql.

BEGIN;

-- Функция возвращает свободные места в зале выбранного сеанса.
-- NOT EXISTS исключает места, которые зрители уже забронировали или оплатили.
CREATE OR REPLACE FUNCTION public.free_seats(p_screening_id integer)
RETURNS TABLE (seat_id integer, row_no integer, seat_no integer)
LANGUAGE sql AS $$
    SELECT p.seat_id, p.row_no, p.seat_no
    FROM public.screenings s
    JOIN public.seats p ON p.hall_id = s.hall_id
    WHERE s.screening_id = p_screening_id
      AND s.starts_at > clock_timestamp()
      AND NOT EXISTS (
          SELECT 1 FROM public.bookings b
          WHERE b.screening_id = s.screening_id
            AND b.seat_id = p.seat_id
            AND b.status IN ('reserved', 'paid')
      )
    ORDER BY p.row_no, p.seat_no;
$$;

COMMENT ON FUNCTION public.free_seats(integer) IS 'Свободные места на выбранном сеансе';

COMMIT;
