# syntax=docker/dockerfile:1
# Caddy with caddy-l4, built by setup.sh on top of CADDY_IMAGE from .env:
# it hands TLS for turn.MISCORD_DOMAIN on 443 to LiveKit's TURN server, so
# calls get through networks that only let HTTPS out.
ARG CADDY_IMAGE
FROM ${CADDY_IMAGE%-alpine}-builder-alpine AS build
RUN xcaddy build --with github.com/mholt/caddy-l4@v0.1.3

FROM ${CADDY_IMAGE}
COPY --from=build /usr/bin/caddy /usr/bin/caddy
