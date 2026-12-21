# Invite links (invites.py), built by setup.sh.
FROM python:3.13-slim
RUN pip install --no-cache-dir aiohttp==3.14.5
COPY invites.py /invites.py
USER nobody
CMD ["python", "-u", "/invites.py"]
