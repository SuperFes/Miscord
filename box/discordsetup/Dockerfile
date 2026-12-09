# The Discord bridge's guide (discordsetup.py), built by setup.sh. Runs as
# MISCORD_UID (compose), to read the bridge's database.
FROM python:3.13-slim
RUN pip install --no-cache-dir aiohttp==3.14.5 cryptography==46.0.3
COPY discordsetup.py /discordsetup.py
CMD ["python", "-u", "/discordsetup.py"]
