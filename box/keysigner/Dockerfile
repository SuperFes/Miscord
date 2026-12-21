# Cross-signs the box's bots that can't themselves (keysigner.py), built by
# setup.sh. Runs as MISCORD_UID (compose), to read maubot's database.
FROM python:3.13-slim
RUN pip install --no-cache-dir aiohttp==3.14.5 cryptography==46.0.3
COPY keysigner.py /keysigner.py
CMD ["python", "-u", "/keysigner.py"]
