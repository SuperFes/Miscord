# Anonymous polls' vote counter (polls.py), built by setup.sh.
FROM python:3.13-slim
RUN pip install --no-cache-dir aiohttp==3.14.5
COPY polls.py /polls.py
CMD ["python", "-u", "/polls.py"]
