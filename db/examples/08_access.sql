-- 08. Дополнительный пример проверки прав доступа

-- Используйте учётную запись с правом CREATEROLE и необходимыми правами на таблицы.
-- В pgAdmin выделите и выполните каждый из трёх блоков по очереди в одной вкладке.
-- Имя cinema_r2_demo_analyst должно быть свободно. Учебная роль существует до ROLLBACK.

-- 1. Разрешаем аналитику читать таблицы для отчёта. Ожидаем «да, нет, нет» (true, false, false).
BEGIN;
CREATE ROLE cinema_r2_demo_analyst NOLOGIN;
GRANT USAGE ON SCHEMA public TO cinema_r2_demo_analyst;
GRANT SELECT ON public.movies, public.halls, public.screenings, public.tickets
TO cinema_r2_demo_analyst;

SELECT has_table_privilege('cinema_r2_demo_analyst', 'public.tickets', 'SELECT') AS "Чтение билетов",
       has_table_privilege('cinema_r2_demo_analyst', 'public.tickets', 'UPDATE') AS "Изменение билетов",
       has_table_privilege('cinema_r2_demo_analyst', 'public.users', 'SELECT') AS "Чтение пользователей";

-- 2. Отзываем доступ к билетам. Ожидаем «нет» (false) в столбце «Чтение билетов».
REVOKE SELECT ON public.tickets FROM cinema_r2_demo_analyst;
SELECT has_table_privilege('cinema_r2_demo_analyst', 'public.tickets', 'SELECT') AS "Чтение билетов";

-- 3. Отменяем создание учебной роли и выдачу прав. Ожидаем «да» (true).
ROLLBACK;
SELECT NOT EXISTS (
    SELECT 1 FROM pg_roles WHERE rolname = 'cinema_r2_demo_analyst'
) AS "Учебная роль удалена";
