-- 09. Дополнительный пример INSERT, UPDATE, DELETE и полного отката

-- Запустите целиком. Добавляем пробный фильм, меняем длительность и удаляем эту запись.
BEGIN;
INSERT INTO movies (title, duration_min, genre, release_year)
VALUES ('Пробный показ', 90, 'Драма', 2026)
RETURNING movie_id AS "Код фильма", title AS "Название",
          duration_min AS "Длительность, мин", genre AS "Жанр",
          release_year AS "Год выпуска", poster_url AS "Постер",
          description AS "Описание", age_rating AS "Возрастное ограничение";
UPDATE movies SET duration_min = 95
WHERE title = 'Пробный показ' AND release_year = 2026
RETURNING movie_id AS "Код фильма", title AS "Название",
          duration_min AS "Длительность, мин", genre AS "Жанр",
          release_year AS "Год выпуска", poster_url AS "Постер",
          description AS "Описание", age_rating AS "Возрастное ограничение";
DELETE FROM movies
WHERE title = 'Пробный показ' AND release_year = 2026
RETURNING movie_id AS "Код фильма", title AS "Название",
          duration_min AS "Длительность, мин", genre AS "Жанр",
          release_year AS "Год выпуска", poster_url AS "Постер",
          description AS "Описание", age_rating AS "Возрастное ограничение";
ROLLBACK;
