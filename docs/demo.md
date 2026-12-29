# From reservation to revenue

Sign in as `viewer1@example.org`. Open a second, private browser window as `admin@example.org`. Keep **Dashboard / Analytics** open in the admin window with all halls and the full date range selected.

## 1. Choose two seats

Open a future screening and select two free seats. The example shows row 4, seats 5 and 6 at 2,000 KZT each. Your dates, seats and price can differ.

![Two seats selected at a total price of 4,000 KZT](images/confirm.jpg)

## 2. Confirm the booking

Choose **Book** in the confirmation dialog. The two seats appear separately in **My bookings**. Note the booking numbers so you can find them in the admin window.

![Two new reservations for the same screening in My bookings](images/bookings.jpg)

## 3. Record one payment and cancel the other seat

Refresh the dashboard after each action. In the admin window, find the first booking in **Bookings** and mark it as paid. In the viewer window, cancel the second reservation before the screening starts.

| State, compared with the start | Seats booked | Tickets sold | Revenue at 2,000 KZT per seat |
| --- | ---: | ---: | ---: |
| Two seats reserved | +2 | 0 | 0 KZT |
| First seat paid | +2 | +1 | +2,000 KZT |
| Second seat cancelled | +1 | +1 | +2,000 KZT |

Reopen the seat map. The cancelled seat is available again and the paid seat remains occupied.

## Check the data directly

Open an interactive SQL session from the project root.

```sh
docker compose exec db psql -U postgres -d qazaqcine
```

Paste the [seat history query](../db/seat_history.sql) or use this reconciliation query.

```sql
SELECT count(*) FILTER (WHERE b.status IN ('reserved','paid')) AS seats_booked,
       count(t.booking_id) AS tickets_sold,
       sum(t.paid_kzt) AS revenue_kzt
FROM bookings AS b
LEFT JOIN tickets AS t USING (booking_id);
```

The untouched seed returns 135 booked seats, 110 tickets and 225,400 KZT. It includes 12 films, 3 halls, 288 physical seats, 105 screenings and 180 booking records. Each screening has its own seat inventory.

## Fresh schedule

The initial load creates a schedule from six days before setup to fourteen days after it, using Almaty time. Stopping the app keeps its data. To start a second, empty demo later without deleting any history, stop the original and choose a new Compose project name.

```sh
docker compose down
docker compose -p qc-fresh up -d --build --wait
```

Repeat both password commands from the [README](../README.md) with `docker compose -p qc-fresh exec` in place of `docker compose exec`. Use the same project name for subsequent commands. If port 5000 is occupied, add `WEB_PORT=5050` to the local `.env` and open [port 5050](http://127.0.0.1:5050/).
