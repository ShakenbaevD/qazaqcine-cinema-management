# QazaqCine

**Cinema booking and sales analytics** · PostgreSQL 18 · PL/pgSQL · Python · Flask · Three.js

**Sole developer — Diyar Shakenbayev**

I designed and built QazaqCine independently, from the PostgreSQL schema to the Flask web app and analytics dashboard. Viewers can preview the screen from a seat, reserve up to six seats together and cancel unpaid bookings. Cinema staff can schedule screenings, record payments and track ticket sales and occupancy.

In a concurrency test, **eight viewers tried to book the same seat at once. Only one reservation succeeded.**

[Booking demo](docs/demo.md) · [Database diagram](docs/images/schema.png) · [SQL analysis](db/seat_history.sql) · [Project background](docs/credits.md)

![Two adjacent seats selected for a screening, with a preview of the view from row four](docs/images/seat-selection.jpg)

## What I built

| Component | Implementation |
| --- | --- |
| Database | I designed a [seven-table schema](db/init/01_schema.sql), wrote [30 SQL queries](db/examples/queries.sql) and created [eight indexes and three reporting views](db/init/03_views_indexes.sql). |
| Booking | I wrote the [seat availability function](db/init/04_functions.sql), [two stored procedures](db/init/05_procedures.sql) and [five triggers](db/init/06_triggers.sql) that enforce booking and ticket rules. |
| Viewer experience | I built [film search and showtimes](app/viewer.py), a [3D seat preview](app/static/hall3d.js) and the [reservation flow](app/booking.py). |
| Cinema operations | I built the [admin panel](app/admin_catalog.py) and a [dashboard](app/dashboard.py) with date and hall filters, five metrics and three charts. |
| Testing | I tested guest, viewer and admin workflows, including conflicting requests. I also wrote examples for [transaction rollback](db/examples/07_transactions.sql) and [database access control](db/examples/08_access.sql). |

## What happens when two people choose the same seat?

The seat map can become stale while a viewer is deciding. The database checks the booking again when the viewer clicks **Book**.

1. Flask submits the selected seats in one [transaction](app/booking.py). It calls `reserve_seat` in seat ID order.
2. A [partial unique index](db/init/03_views_indexes.sql) allows just one active booking per screening and seat. A conflict rolls back the entire order, including any seats already inserted.
3. A cancellation frees the seat while preserving the old booking. When staff record payment, a trigger creates a ticket at the screening price. An issued ticket cannot be edited or deleted through the normal booking flow.

The [concurrency check](tests/test_booking.py) uses eight signed-in clients. A separate [SQL test](tests/integrity.sql) checks that a conflict on the second seat leaves the first seat available.

## What happens to cancelled seats?

I grouped bookings by **screening and seat** to see how often the same seat had both a cancellation and a sale. Counting each pair once prevents multiple cancellations from inflating the result.

| Result on the seeded schedule | Value |
| --- | ---: |
| Screening and seat pairs with a cancellation | 45 |
| Pairs that also had a paid ticket | 15 |
| Share with a paid ticket | 33.3% |
| Value of those tickets | 31,200 KZT |

[Run the query](db/seat_history.sql). These are fictional records. The schema stores when each booking was created but does not record the cancellation time, so this analysis cannot measure time to resale.

![Admin dashboard showing sales, ticket counts, reservations and occupancy by hall](docs/images/dashboard.jpg)

The dashboard counts reserved and paid seats as occupied. Revenue comes from tickets alone. Each refresh runs [five SQL queries](app/sql/12_dashboard.sql) in a single read-only transaction. The screenshot shows the demo after several changes.

## Run locally

Use Docker Compose v2 and Python 3.11 or newer. From the repository root, run the following commands. On Windows, `py` can replace `python`.

```sh
python scripts/setup_demo.py
docker compose up -d --build --wait
docker compose exec web python -m flask --app app set-password viewer1@example.org
docker compose exec web python -m flask --app app set-password admin@example.org
```

Choose a different password at each prompt. Open [QazaqCine](http://127.0.0.1:5000/) and sign in as `viewer1@example.org`. Follow the [two-seat demo](docs/demo.md) to see how a reservation changes the dashboard. The administrator account is `admin@example.org`.

The setup script generates a private `.env` once. PostgreSQL stays on the Compose network. Flask connects as the [application role](db/web_role.sql). This configuration is for local demonstrations. Payments are recorded manually, and posters load from TMDB.

Run `docker compose down` to stop the demo. Your data stays in the volume. [Setup notes](docs/demo.md#fresh-schedule) explain how to start with a new schedule.

## Verify the results

```sh
docker compose --profile test run --rm --build checks
```

The [runner](tests/run_tests.py) creates a uniquely named database for each suite. It also executes the [30 SQL examples](db/examples/queries.sql), checks the demo totals and verifies booking and ticket integrity. The [GitHub Actions workflow](.github/workflows/integration.yml) runs the checks on pushes and pull requests.

| Local integration run | Passed |
| --- | ---: |
| Search, login and access | 26/26 |
| Reservations and cancellations | 25/25 |
| Admin operations and scheduling | 43/43 |
| Dashboard and filters | 20/20 |
| **Total** | **114/114** |

Verified with PostgreSQL 18.6, Python 3.13, Flask 3.1.3 and psycopg 3.3.4 on Windows. These results are from a native run of the test suite.
