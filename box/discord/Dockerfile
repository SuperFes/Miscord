# mautrix-discord with Miscord's changes: the person who signed the bridge in
# with their bot speaks on Discord through the channel's webhook, under their
# own name and picture, as everyone else here does, instead of as the bot
# (owner-through-webhook.patch); custom emoji sent from here reach Discord as
# Discord's own, the server's brought-over ones included, in messages and
# reactions (custom-emoji.patch).
#
# The source is the release DISCORD_IMAGE is, built as upstream's
# Dockerfile builds it, put in place of the release's own binary.
ARG DISCORD_IMAGE=dock.mau.dev/mautrix/discord:v0.7.7

FROM golang:1-alpine3.24 AS builder
ARG DISCORD_VERSION=v0.7.7
RUN apk add --no-cache git ca-certificates build-base olm-dev
RUN git clone --depth 1 --branch "$DISCORD_VERSION" https://github.com/mautrix/discord /build
WORKDIR /build
COPY owner-through-webhook.patch custom-emoji.patch ./
RUN git apply owner-through-webhook.patch custom-emoji.patch && go build -o /usr/bin/mautrix-discord

FROM ${DISCORD_IMAGE}
# The release's binary has libolm built in; ours links Alpine's, which the
# release image (Alpine too, the same version) leaves out.
RUN apk add --no-cache olm
COPY --from=builder /usr/bin/mautrix-discord /usr/bin/mautrix-discord
