-- Count each screening/seat once, even if several cancellations exist.
-- The seed has a booking creation time, but no cancellation timestamp.
WITH seat_history AS (
    SELECT b.screening_id, b.seat_id,
           bool_or(b.status = 'cancelled') AS had_cancellation,
           bool_or(b.status = 'paid') AS has_sale,
           sum(t.paid_kzt) AS ticket_total
    FROM bookings AS b
    LEFT JOIN tickets AS t USING (booking_id)
    GROUP BY b.screening_id, b.seat_id
)
SELECT count(*) FILTER (WHERE had_cancellation) AS seats_with_cancellation,
       count(*) FILTER (WHERE had_cancellation AND has_sale) AS also_sold,
       coalesce(sum(ticket_total) FILTER (WHERE had_cancellation AND has_sale), 0) AS sales_kzt,
       round(100.0 * count(*) FILTER (WHERE had_cancellation AND has_sale)
             / nullif(count(*) FILTER (WHERE had_cancellation), 0), 1) AS sold_pct
FROM seat_history;
