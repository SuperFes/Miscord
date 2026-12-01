#!/bin/sh
# A throwaway PulseAudio on localhost:4713 with a silent sink, for the tests
# that change other apps' volumes, so they never touch the desktop's sound.
#
#   scripts/test-pulse.sh start   # then: MISCORD_TEST_PULSE=tcp:127.0.0.1:4713 cargo test
#   scripts/test-pulse.sh stop
#
# Anyone who can reach the port may use it; never expose it beyond localhost.
set -eu

NAME=miscord-test-pulse

case "${1:-start}" in
start)
    if docker ps -q --filter "name=^$NAME$" | grep -q .; then
        echo "already running on tcp:127.0.0.1:4713"
        exit 0
    fi
    docker rm -f "$NAME" >/dev/null 2>&1 || true
    docker build -q -t "$NAME" - >/dev/null <<'DOCKERFILE'
FROM debian:stable-slim
RUN apt-get update && apt-get install -y --no-install-recommends pulseaudio && rm -rf /var/lib/apt/lists/*
RUN useradd -m pulse-test
USER pulse-test
CMD ["pulseaudio", "--exit-idle-time=-1", "--daemonize=no", "--disallow-exit", "-n", \
     "--load=module-null-sink sink_name=test", \
     "--load=module-native-protocol-tcp auth-anonymous=1 port=4713", \
     "--load=module-always-sink"]
DOCKERFILE
    docker run -d --name "$NAME" -p 127.0.0.1:4713:4713 "$NAME" >/dev/null
    echo "running on tcp:127.0.0.1:4713"
    ;;
stop)
    docker rm -f "$NAME" >/dev/null 2>&1 || true
    ;;
*)
    echo "usage: $0 start|stop" >&2
    exit 2
    ;;
esac
