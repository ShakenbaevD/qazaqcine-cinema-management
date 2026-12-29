"""Generate unique credentials once per local checkout. Leave existing settings intact."""
from pathlib import Path
import os
import secrets

ROOT = Path(__file__).resolve().parents[1]


def main():
    dest = ROOT / ".env"
    try:
        fd = os.open(dest, os.O_WRONLY | os.O_CREAT | os.O_EXCL, 0o600)
    except FileExistsError:
        print("Keeping the existing .env file.")
        return
    with os.fdopen(fd, "w", encoding="ascii", newline="\n") as config:
        for key in ("POSTGRES_PASSWORD", "WEB_DB_PASSWORD", "SECRET_KEY"):
            config.write(f"{key}={secrets.token_hex(32)}\n")
    print("Created .env for local use. Keep it private.")


if __name__ == "__main__":
    main()
