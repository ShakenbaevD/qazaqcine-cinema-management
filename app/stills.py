"""Scenes shown on the screen of the 3D hall. The images are hosted by themoviedb.org.

This is decoration for the 3D view, so it is kept out of the database.
The first scene of every film is its best known moment.
A film that is not listed here shows its poster and title instead.
"""

BASE = "https://image.tmdb.org/t/p/w1280/"

STILLS = {
    ("Рататуй", 2007): ("dmkp9IoWaPQMrXBtUspxvrWD0cq", "zeoaHdXRDd5IoUiMVsNhwTZm78B", "45JVC6EwChv7VfFJ3g5V665pdT6"),
    ("Тайна Коко", 2017): ("g7CHF8gTLGooTbP4GznIGwaqAGL", "lxfCCC41yC4KEHBYtB7E0YsWA9c", "gKZAQ3b9yApxFunUBlS5Mp74QG4"),
    ("Вверх", 2009): ("pBhZUIXrtwqcztVuiP39d5dHjJb", "h8C7KZwCJO5DN7jPifc7AoIjx7k", "4O9qGf2JBupQeKPK3BgI9Y96zLz"),
    ("Головоломка", 2015): ("j29ekbcLpBvxnGk6LjdTc2EI5SA", "okJXzeIpbdx7q8rQjJwBNr8VTEk", "o3i6AfTcWAuNvzAUV3q5lOmi6Gx"),
    ("Интерстеллар", 2014): ("pbrkL804c8yAv3zBZR4QPEafpAR", "wQxPlS65wgy6Ik7N80bsMpAkjyf", "5C3RriLKkIAQtQMx85JLtu4rVI2"),
    ("Начало", 2010): ("gqby0RhyehP3uRrzmdyUZ0CgPPe", "ztZ4vw151mw04Bg6rqJLQGBAmvn", "28kKbSUvUz6P5RE1AuMJMO7IMfK"),
    ("Марсианин", 2015): ("lzMS0CI3FLQYC5EgJoWeIaEt0lm", "qJfF062BqxitA5v0hbyGVz9wvFl", "oiaAHnlJjdkO4shP0UGNNTjEaIM"),
    ("Один дома", 1990): ("ggsFfHsG3Ippii2BxZEXU0dPWtN", "6QvbK1Ov8fxa6bbkz3s94RTOimh", "tERcRxFNJNkKokjBcWjKt91kmj7"),
    ("Один дома 2: Затерянный в Нью-Йорке", 1992): ("6oVFtXQVnvPolU0RKBfOX9AKbu4", "s95FxV24ZQ6JL5NBHQLVhl4LtWF", "fQnV4H8Yd46nvyuoEaUgWmt9RjC"),
    ("Зверополис", 2016): ("lEQDD5ntxEVH85DLKSIOQ6M5Dlc", "msjKv9yh7piKhIPg6UwjqmRqbWM", "uy4s1b0taM14zpyjpwVjUA7xYZH"),
    ("Душа", 2020): ("ijnaE8IU7XC5kA8uZbTxq6SmSnH", "4HcgqYARkfkkdP4zUcfOXN7yNmv", "vJRlPwWGCeskWpzLgqAl74JP6tc"),
    ("Лука", 2021): ("tJf2o4gseaNo58KDQSaStu7H4Vf", "qtVYMi4gkTB7xNNsMyG2z3UHGMU", "64WWaMwPbXKUCYHB90dmLOHcDKE"),
}


def stills_for(title, release_year):
    return [BASE + name + ".jpg" for name in STILLS.get((title, release_year), ())]
