# Workflows' bot (workflows.py), built by setup.sh. tzdata for the
# schedules' time zones, which the slim image leaves out.
FROM python:3.13-slim
RUN pip install --no-cache-dir aiohttp==3.14.5 tzdata==2025.3
COPY workflows.py gameservers.py livealerts.py /
USER nobody
CMD ["python", "-u", "/workflows.py"]
