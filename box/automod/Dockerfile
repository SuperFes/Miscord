# AutoMod's bot (automod.py), built by setup.sh.
FROM python:3.13-slim
RUN pip install --no-cache-dir aiohttp==3.14.5
COPY automod.py /automod.py
USER nobody
CMD ["python", "-u", "/automod.py"]
