# The stream-key service for going live (live.py), built by setup.sh.
FROM python:3.13-slim
RUN pip install --no-cache-dir livekit-api==2.0.1 aiohttp==3.14.5
COPY live.py /live.py
USER nobody
CMD ["python", "-u", "/live.py"]
