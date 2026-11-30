#!/bin/sh
# A throwaway Synapse on localhost:8008 for the integration tests.
#
#   scripts/test-homeserver.sh start   # then: MISCORD_TEST_HOMESERVER=http://localhost:8008 cargo test
#   scripts/test-homeserver.sh stop    # removes the container and its data
#
# Registration is open and rate limits are off, so tests can make their own
# accounts. Never expose it beyond localhost.
set -eu

NAME=miscord-test-synapse
IMAGE=matrixdotorg/synapse:latest
PORT=${MISCORD_TEST_PORT:-8008}

case "${1:-start}" in
start)
    if docker ps -q --filter "name=^$NAME$" | grep -q .; then
        echo "already running on http://localhost:$PORT"
        exit 0
    fi
    docker rm -f "$NAME" >/dev/null 2>&1 || true
    docker volume rm "$NAME" >/dev/null 2>&1 || true
    docker volume create "$NAME" >/dev/null
    docker run --rm -v "$NAME:/data" -e SYNAPSE_SERVER_NAME=localhost -e SYNAPSE_REPORT_STATS=no "$IMAGE" generate >/dev/null
    # Settings for tests, appended to the generated config.
    docker run --rm -i -v "$NAME:/data" --entrypoint sh "$IMAGE" -c 'echo >> /data/homeserver.yaml; cat >> /data/homeserver.yaml' <<'YAML'
enable_registration: true
enable_registration_without_verification: true
rc_message: {per_second: 10000, burst_count: 10000}
rc_registration: {per_second: 10000, burst_count: 10000}
rc_login:
  address: {per_second: 10000, burst_count: 10000}
  account: {per_second: 10000, burst_count: 10000}
  failed_attempts: {per_second: 10000, burst_count: 10000}
rc_joins:
  local: {per_second: 10000, burst_count: 10000}
  remote: {per_second: 10000, burst_count: 10000}
rc_joins_per_room: {per_second: 10000, burst_count: 10000}
rc_invites:
  per_room: {per_second: 10000, burst_count: 10000}
  per_user: {per_second: 10000, burst_count: 10000}
  per_issuer: {per_second: 10000, burst_count: 10000}
rc_room_creation: {per_second: 10000, burst_count: 10000}
rc_presence:
  per_user: {per_second: 10000, burst_count: 10000}
rc_delayed_event_mgmt: {per_second: 10000, burst_count: 10000}
suppress_key_server_warning: true
# Synapse only lets admins publish rooms to its directory by default.
room_list_publication_rules: [{action: allow}]
# Login tokens from a signed-in session stand in for what single sign-on
# hands back.
login_via_existing_session: {enabled: true, require_ui_auth: false}
YAML
    docker run -d --name "$NAME" -v "$NAME:/data" -p "127.0.0.1:$PORT:8008" "$IMAGE" >/dev/null
    printf 'waiting for synapse'
    for _ in $(seq 60); do
        if curl -fs "http://localhost:$PORT/_matrix/client/versions" >/dev/null 2>&1; then
            echo; echo "running on http://localhost:$PORT"
            exit 0
        fi
        printf .
        sleep 1
    done
    echo; docker logs --tail 30 "$NAME"; exit 1
    ;;
stop)
    docker rm -f "$NAME" >/dev/null 2>&1 || true
    docker volume rm "$NAME" >/dev/null 2>&1 || true
    ;;
*)
    echo "usage: $0 start|stop" >&2
    exit 2
    ;;
esac
