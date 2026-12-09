# mautrix-discord with Miscord's change (owner-through-webhook.patch): the
# person who signed the bridge in with their bot speaks on Discord through
# the channel's webhook, under their own name and picture, as everyone else
# here does, instead of as the bot.
#
# The source is the release DISCORD_IMAGE is; built as upstream builds it,
# then put in place of the release's own binary.
ARG DISCORD_IMAGE=dock.mau.dev/mautrix/discord:v0.7.7

FROM golang:1-alpine3.24 AS builder
ARG DISCORD_VERSION=v0.7.7
RUN apk add --no-cache git ca-certificates build-base olm-dev
RUN git clone --depth 1 --branch "$DISCORD_VERSION" https://github.com/mautrix/discord /build
WORKDIR /build
COPY owner-through-webhook.patch .
RUN git apply owner-through-webhook.patch && go build -o /usr/bin/mautrix-discord

FROM ${DISCORD_IMAGE}
COPY --from=builder /usr/bin/mautrix-discord /usr/bin/mautrix-discord
