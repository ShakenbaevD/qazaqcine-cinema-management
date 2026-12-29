"""English text for the data that is stored in Russian.

Descriptions are already in English, see 03_Database_SQL/10_film_details.sql.
For the rest, the database keeps the original values. The site only translates them on screen.
Text that is not listed here (for example a new film) is shown as it was entered.
"""

TITLES = {
    "Рататуй": "Ratatouille",
    "Тайна Коко": "Coco",
    "Вверх": "Up",
    "Головоломка": "Inside Out",
    "Интерстеллар": "Interstellar",
    "Начало": "Inception",
    "Марсианин": "The Martian",
    "Один дома": "Home Alone",
    "Один дома 2: Затерянный в Нью-Йорке": "Home Alone 2: Lost in New York",
    "Зверополис": "Zootopia",
    "Душа": "Soul",
    "Лука": "Luca",
}

OTHER = {
    # Genres
    "Анимация": "Animation", "Боевик": "Action", "Детектив": "Detective",
    "Документальный": "Documentary", "Драма": "Drama", "Комедия": "Comedy",
    "Мелодрама": "Romance", "Приключения": "Adventure", "Семейный": "Family",
    "Триллер": "Thriller", "Ужасы": "Horror", "Фантастика": "Sci-fi", "Фэнтези": "Fantasy",
    # Halls
    "Алатау": "Alatau", "Каспий": "Caspian", "Жетысу": "Zhetysu",
    # Demo administrator
    "Администратор": "Administrator",
}

ENGLISH = {**TITLES, **OTHER}


def english(text):
    return ENGLISH.get(text, text)


def titles_matching(search):
    """Russian titles whose English version contains the search text."""
    return [ru for ru, en in TITLES.items() if search.lower() in en.lower()]
