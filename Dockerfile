FROM python:3.13-slim
ENV PYTHONDONTWRITEBYTECODE=1 PYTHONUNBUFFERED=1
WORKDIR /cinema
COPY requirements.txt .
RUN python -m pip install --no-cache-dir -r requirements.txt && useradd --create-home cinema
COPY app/ app/
COPY db/ db/
COPY tests/ tests/
USER cinema
WORKDIR /cinema/app
EXPOSE 5000
CMD ["python", "app.py"]
