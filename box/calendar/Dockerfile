# Calendar feeds (calendar_feeds.py), built by setup.sh.
FROM python:3.13-slim
RUN pip install --no-cache-dir aiohttp==3.14.5 tzdata==2026.1
COPY calendar_feeds.py /app/calendar_feeds.py
WORKDIR /app
CMD ["python", "-u", "/app/calendar_feeds.py"]
