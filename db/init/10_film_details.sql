-- 10. Film details for the website.
-- The initial sample data has short Russian descriptions and no posters.
-- This script adds a poster link and an English description to each of the 12 films.
-- It only updates two columns of movies: no new tables, the schema is not changed.
-- Run after 01_schema.sql and 02_test_data.sql (any time after 02). Safe to run more than once.
-- The poster images are hosted by themoviedb.org (TMDB).
UPDATE movies AS m
SET poster_url = 'https://image.tmdb.org/t/p/w500/' || d.file,
    description = d.description
FROM (VALUES
    ('Рататуй', 2007, 't3vaWRPSf6WjDSamIkKDs1iQWna.jpg',
     'Remy is a rat with an exceptional sense of smell and one impossible dream: to become a chef. When he ends up beneath a famous Paris restaurant, he meets Linguini, a shy kitchen worker who can barely boil water. Together they come up with an unusual way to cook, with Remy hidden under a chef''s hat. Now they have to keep the secret from a suspicious head chef and impress the toughest food critic in the city.'),
    ('Тайна Коко', 2017, '6Ryitt95xrO8KXuqRGm1fUuNwqF.jpg',
     'Twelve-year-old Miguel lives for music, but his family of shoemakers has banned it for generations. On the Day of the Dead he borrows the guitar of his idol and suddenly finds himself in the bright and noisy Land of the Dead. To get home before sunrise he needs the blessing of his ancestors. With the help of Hector, a charming trickster, he begins to uncover the real story behind his family''s silence.'),
    ('Вверх', 2009, 'mFvoEwSfLqbcWwFsDjQebn9bzFe.jpg',
     'Carl Fredricksen, a 78-year-old balloon seller, has waited all his life for the adventure he promised his wife Ellie. About to lose his home, he ties thousands of balloons to the roof and sets off for South America by air. Only then does he discover Russell, a talkative young explorer, standing on the porch. The unlikely pair find a lost world, a rare bird, a talking dog and a reason to look forward again.'),
    ('Головоломка', 2015, '2H1TmgdfNtsKlU9jKdeNyYL5y8T.jpg',
     'Inside the mind of eleven-year-old Riley, five emotions run the control room: Joy, Sadness, Anger, Fear and Disgust. When the family moves to San Francisco, everything familiar disappears and the team loses control. Joy and Sadness are swept far away from headquarters, into the maze of long-term memory. On the way back through dreams, imagination and forgotten friends, Joy learns why Riley needs every one of her feelings.'),
    ('Интерстеллар', 2014, 'yQvGrMoipbRoddT0ZR8tPoR7NfX.jpg',
     'In the near future, dust storms and failing crops are slowly making Earth impossible to live on. Cooper, a former pilot who became a farmer, is asked to lead a secret mission through a wormhole near Saturn. His crew must find a planet where people could start again. But time moves differently out there, and every hour spent on a distant world may cost him years with the children he left behind.'),
    ('Начало', 2010, 'ljsZTbVsrQSqZgWeep2B1QiDKuh.jpg',
     'Dom Cobb is the best in an unusual trade: he steals secrets from people while they dream. The work has cost him his home and the chance to see his children. A powerful businessman offers him a way back, but this time the job is the opposite of theft. Cobb and his team must plant an idea in the mind of an heir, going down through dreams within dreams, where it becomes harder to tell what is real.'),
    ('Марсианин', 2015, '5BHuvQ6p9kfc091Z8RiFNhCwL4b.jpg',
     'During a violent storm on Mars, astronaut Mark Watney is thought to be dead and his crew leaves without him. He wakes up alone, wounded, with a damaged radio and food for only a limited time. Using botany, engineering and a stubborn sense of humour, he starts growing potatoes and looking for a way to contact Earth. Millions of kilometres away, NASA and his crew risk everything to bring him home.'),
    ('Один дома', 1990, 'onTSipZ8R3bliBdKfPtsDuHTdlL.jpg',
     'In the rush before a Christmas trip to Paris, the huge McCallister family forgets eight-year-old Kevin at home. At first it is a dream come true: junk food, films and nobody to give orders. Then he notices that two burglars, Harry and Marv, have chosen his house. While his mother tries every possible way to get back, Kevin turns the house into a fortress full of clever traps.'),
    ('Один дома 2: Затерянный в Нью-Йорке', 1992, 'uuitWHpJwxD1wruFl2nZHIb4UGN.jpg',
     'A year later the McCallisters are travelling again, and Kevin gets on the wrong plane at the airport. Instead of Florida he lands in New York, with his father''s bag, a credit card and the whole city to himself. He moves into a luxury hotel and enjoys every minute of it. But Harry and Marv have escaped from prison and plan to rob a toy shop on Christmas Eve, so Kevin prepares a new set of traps.'),
    ('Зверополис', 2016, 'hlK0e0wAQ3VLuJcsfIYPvb4JVud.jpg',
     'In the city of Zootopia, predators and prey live side by side and anyone can be anything, at least in theory. Judy Hopps becomes the first rabbit in the police force, only to be given parking duty. To prove herself she takes on the case of a missing otter and has just 48 hours to solve it. Her only lead is Nick Wilde, a smooth-talking fox, and together they discover a plot that concerns the whole city.'),
    ('Душа', 2020, 'hm58Jw4Lw8OIeECIq5qyPYhAeRJ.jpg',
     'Joe Gardner teaches music at a school in New York and dreams of playing jazz on a real stage. On the day he finally gets his chance, an accident sends his soul to the place where new souls receive their personalities. There he meets 22, who has spent centuries refusing to be born. While Joe looks for a way back to his body, the two of them find out that life is about more than one big goal.'),
    ('Лука', 2021, '9x4i9uKGXt8IiiIF5Ey0DIoY738.jpg',
     'Luca is a young sea monster who looks human as soon as he is dry. Curious about life on land, he follows his fearless friend Alberto to a small town on the Italian coast. They spend the summer eating pasta, racing down the hills and dreaming of their own Vespa. To win the money for it they team up with a local girl, Giulia, while hiding from everyone what a single splash of water could reveal.')
) AS d(title, release_year, file, description)
WHERE m.title = d.title AND m.release_year = d.release_year;
