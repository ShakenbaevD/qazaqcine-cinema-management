-- Run with psql once, after the schema and demo data have been loaded.
\getenv web_password WEB_DB_PASSWORD
BEGIN;
CREATE ROLE qc_web LOGIN PASSWORD :'web_password' NOSUPERUSER NOCREATEDB NOCREATEROLE;
GRANT USAGE ON SCHEMA public TO qc_web;
GRANT SELECT ON movies, halls, seats, screenings, users, bookings, tickets TO qc_web;
GRANT INSERT, UPDATE, DELETE ON movies, halls, screenings TO qc_web;
GRANT INSERT, DELETE ON seats TO qc_web;
GRANT INSERT, UPDATE ON users, bookings TO qc_web;
GRANT INSERT ON tickets TO qc_web;
GRANT USAGE ON ALL SEQUENCES IN SCHEMA public TO qc_web;
COMMIT;
