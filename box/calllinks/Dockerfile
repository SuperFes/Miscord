# Call links (calllinks.py and the guest's page), built by setup.sh.
FROM python:3.13-slim
RUN pip install --no-cache-dir livekit-api==2.0.1 aiohttp==3.14.5
# LiveKit's browser SDK, kept here rather than fetched by each guest from a CDN.
ADD https://cdn.jsdelivr.net/npm/livekit-client@2.5.0/dist/livekit-client.umd.js /static/livekit-client.js
COPY static/ /static/
COPY calllinks.py /calllinks.py
RUN chmod a+r /static/*
USER nobody
CMD ["python", "-u", "/calllinks.py"]
