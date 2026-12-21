#!/bin/sh
# A throwaway Synapse on localhost:8008 for the integration tests, with a
# LiveKit SFU (localhost:7880) and Element's JWT service (localhost:8070)
# for calls, advertised as its MatrixRTC focus, and the box's counter for
# anonymous polls (localhost:8090), and AutoMod's bot (in Synapse's network,
# so each reaches the other on localhost), and call links (localhost:8092),
# invite links (localhost:8094), and mautrix's WhatsApp bridge, its sign-in API on localhost:29318, and
# hookshot (webhooks and feeds), its webhooks and widget API on localhost:9002.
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
LIVEKIT=miscord-test-livekit
JWT=miscord-test-lk-jwt
POLLS=miscord-test-polls
POLLS_TOKEN=test-polls-as-token
AUTOMOD=miscord-test-automod
WORKFLOWS=miscord-test-workflows
CALLLINKS=miscord-test-calllinks
INVITES=miscord-test-invites
WHATSAPP=miscord-test-whatsapp
WHATSAPP_IMAGE=dock.mau.dev/mautrix/whatsapp:v0.2611.0
HOOKSHOT=miscord-test-hookshot
HOOKSHOT_IMAGE=$(sed -n 's/^HOOKSHOT_IMAGE=//p' "$(dirname "$0")/../box/.env.example")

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
    # Federation over TLS on 8448, self-signed: the JWT service checks the
    # OpenID tokens calls are joined with through it.
    tmp=$(mktemp -d)
    openssl req -x509 -newkey rsa:2048 -nodes -days 30 -subj /CN=localhost \
        -keyout "$tmp/tls.key" -out "$tmp/tls.crt" >/dev/null 2>&1
    tar -C "$tmp" -cf - tls.key tls.crt | docker run --rm -i -v "$NAME:/data" --entrypoint sh "$IMAGE" \
        -c 'tar -C /data -xf - && chown 991:991 /data/tls.key /data/tls.crt'
    rm -rf "$tmp"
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
# Calls: federation for the JWT service, LiveKit as the focus, and delayed
# events so a crashed client's membership goes away.
listeners:
  - {port: 8008, type: http, tls: false, bind_addresses: ['0.0.0.0'], x_forwarded: true,
     resources: [{names: [client, federation], compress: false}]}
  - {port: 8448, type: http, tls: true, bind_addresses: ['0.0.0.0'], resources: [{names: [federation]}]}
tls_certificate_path: /data/tls.crt
tls_private_key_path: /data/tls.key
public_baseurl: http://localhost:8008/
serve_client_wellknown: true
extra_well_known_client_content:
  org.matrix.msc4143.rtc_foci: [{type: livekit, livekit_service_url: "http://localhost:8070"}]
  com.miscord.polls: {url: "http://localhost:8090/polls"}
  com.miscord.call_links: {url: "http://localhost:8092/calllinks"}
  com.miscord.invites: {url: "http://localhost:8094/invites"}
  com.miscord.bridges: {whatsapp: {url: "http://localhost:29318/_matrix/provision"}}
# The polls counter checks who's in a room through Synapse (MSC4502).
app_service_config_files: [/data/polls.yaml, /data/automod.yaml, /data/workflows.yaml, /data/calllinks.yaml, /data/invites.yaml, /data/whatsapp.yaml, /data/hookshot.yaml]
# Thread subscriptions (MSC4306), for followed threads, and switching a
# session's pusher off (MSC3881), for the sessions list.
experimental_features: {msc4140_enabled: true, msc4306_enabled: true, msc3881_enabled: true, msc4502_enabled: true, msc3814_enabled: true, msc3381_polls_enabled: true}
max_event_delay_duration: 24h
YAML
    docker run --rm -i -v "$NAME:/data" --entrypoint sh "$IMAGE" -c 'cat > /data/polls.yaml' <<YAML
id: miscord-polls
as_token: "$POLLS_TOKEN"
hs_token: test-polls-hs-token
sender_localpart: _miscord_polls
namespaces: {users: [], rooms: [], aliases: []}
url: null
rate_limited: false
io.element.msc4502.scopes: ["urn:matrix:client:io.element.msc4502:rooms:is_joined"]
YAML
    docker run --rm -i -v "$NAME:/data" --entrypoint sh "$IMAGE" -c 'cat > /data/automod.yaml' <<'YAML'
id: miscord-automod
as_token: test-automod-as-token
hs_token: test-automod-hs-token
sender_localpart: automod
namespaces: {users: [{exclusive: true, regex: '@automod:localhost'}], rooms: [], aliases: []}
url: http://localhost:8091
rate_limited: false
YAML
    docker run --rm -i -v "$NAME:/data" --entrypoint sh "$IMAGE" -c 'cat > /data/workflows.yaml' <<'YAML'
id: miscord-workflows
as_token: test-workflows-as-token
hs_token: test-workflows-hs-token
sender_localpart: workflows
namespaces: {users: [{exclusive: true, regex: '@workflows:localhost'}], rooms: [], aliases: []}
url: http://localhost:8093
rate_limited: false
YAML
    docker run --rm -i -v "$NAME:/data" --entrypoint sh "$IMAGE" -c 'cat > /data/calllinks.yaml' <<'YAML'
id: miscord-calllinks
as_token: test-calllinks-as-token
hs_token: test-calllinks-hs-token
sender_localpart: _miscord_calllinks
namespaces: {users: [], rooms: [], aliases: []}
url: null
rate_limited: false
io.element.msc4502.scopes: ["urn:matrix:client:io.element.msc4502:rooms:is_joined"]
YAML
    docker run --rm -i -v "$NAME:/data" --entrypoint sh "$IMAGE" -c 'cat > /data/invites.yaml' <<'YAML'
id: miscord-invites
as_token: test-invites-as-token
hs_token: test-invites-hs-token
sender_localpart: _miscord_invites
namespaces: {users: [{exclusive: true, regex: '@_miscord_invites:localhost'}], rooms: [], aliases: []}
url: null
rate_limited: false
YAML
    # The WhatsApp bridge, as the box has it (box/setup.sh), without
    # encryption or double puppeting: signing in is what's tested.
    docker run --rm -i -v "$NAME:/data" --entrypoint sh "$IMAGE" -c 'cat > /data/whatsapp.yaml' <<'YAML'
id: whatsapp
as_token: test-whatsapp-as-token
hs_token: test-whatsapp-hs-token
url: http://localhost:29318
sender_localpart: whatsappbot
rate_limited: false
namespaces:
  rooms: []
  aliases: []
  users:
    - {regex: '@whatsappbot:localhost', exclusive: true}
    - {regex: '@whatsapp_.*:localhost', exclusive: true}
YAML
    docker rm -f "$WHATSAPP" >/dev/null 2>&1 || true
    docker volume rm "$WHATSAPP" >/dev/null 2>&1 || true
    docker volume create "$WHATSAPP" >/dev/null
    docker run --rm -v "$NAME:/synapse" -v "$WHATSAPP:/data" --entrypoint sh "$IMAGE" -c 'cp /synapse/whatsapp.yaml /data/registration.yaml'
    docker run --rm -i -v "$WHATSAPP:/data" --entrypoint sh "$IMAGE" -c 'cat > /data/config.yaml' <<'YAML'
homeserver: {address: "http://localhost:8008", domain: localhost, software: standard}
appservice:
    address: http://localhost:29318
    hostname: 0.0.0.0
    port: 29318
    id: whatsapp
    bot: {username: whatsappbot, displayname: WhatsApp bridge}
    as_token: test-whatsapp-as-token
    hs_token: test-whatsapp-hs-token
    username_template: whatsapp_{{.}}
database: {type: sqlite3-fk-wal, uri: "file:/data/mautrix-whatsapp.db?_txlock=immediate"}
bridge:
    personal_filtering_spaces: false
    permissions: {"*": relay, localhost: user}
provisioning: {shared_secret: test-whatsapp-provisioning-secret, allow_matrix_auth: true}
encryption: {allow: false}
logging: {min_level: info, writers: [{type: stdout, format: pretty}]}
YAML
    # Hookshot as the box runs it, without encryption: webhooks and feeds,
    # and the widget API Miscord manages them with, signing in through
    # Synapse's OpenID on localhost.
    docker run --rm -i -v "$NAME:/data" --entrypoint sh "$IMAGE" -c 'cat > /data/hookshot.yaml' <<'YAML'
id: hookshot
as_token: test-hookshot-as-token
hs_token: test-hookshot-hs-token
url: http://localhost:9993
sender_localpart: hookshot
rate_limited: false
namespaces: {users: [{exclusive: true, regex: '@_webhooks_.*:localhost'}], rooms: [], aliases: []}
YAML
    docker rm -f "$HOOKSHOT" >/dev/null 2>&1 || true
    docker volume rm "$HOOKSHOT" >/dev/null 2>&1 || true
    docker volume create "$HOOKSHOT" >/dev/null
    docker run --rm -v "$NAME:/synapse" -v "$HOOKSHOT:/data" --entrypoint sh "$IMAGE" -c 'cp /synapse/hookshot.yaml /data/registration.yml'
    docker run --rm -v "$HOOKSHOT:/data" --entrypoint node "$HOOKSHOT_IMAGE" -e \
        "process.stdout.write(require('crypto').generateKeyPairSync('rsa',{modulusLength:4096}).privateKey.export({type:'pkcs8',format:'pem'}))" \
        >"${TMPDIR:-/tmp}/hookshot-passkey.pem"
    docker run --rm -i -v "$HOOKSHOT:/data" --entrypoint sh "$IMAGE" -c 'cat > /data/passkey.pem' <"${TMPDIR:-/tmp}/hookshot-passkey.pem"
    rm -f "${TMPDIR:-/tmp}/hookshot-passkey.pem"
    docker run --rm -i -v "$HOOKSHOT:/data" --entrypoint sh "$IMAGE" -c 'cat > /data/config.yml' <<'YAML'
bridge: {domain: localhost, url: "http://localhost:8008", port: 9993, bindAddress: 0.0.0.0}
passFile: /data/passkey.pem
logging: {level: info, colorize: false}
listeners: [{port: 9002, bindAddress: 0.0.0.0, resources: [webhooks, widgets]}]
bot: {displayname: Hookshot}
permissions: [{actor: localhost, services: [{service: "*", level: manageConnections}]}]
generic: {enabled: true, outbound: false, urlPrefix: "http://localhost:9002/webhook/", userIdPrefix: _webhooks_,
  allowJsTransformationFunctions: false, waitForComplete: false, enableHttpGet: false, includeHookBody: true}
feeds: {enabled: true, pollIntervalSeconds: 5, pollTimeoutSeconds: 10, pollConcurrency: 4}
widgets: {publicUrl: "http://localhost:9002/widgetapi/v1/static/", openIdOverrides: {localhost: "http://localhost:8008"}}
YAML
    docker run -d --name "$NAME" -v "$NAME:/data" -p "127.0.0.1:$PORT:8008" -p 127.0.0.1:8448:8448 \
        -p 127.0.0.1:29318:29318 -p 127.0.0.1:9002:9002 "$IMAGE" >/dev/null
    docker run -d --name "$WHATSAPP" --restart on-failure --network "container:$NAME" -v "$WHATSAPP:/data" "$WHATSAPP_IMAGE" >/dev/null
    docker run -d --name "$HOOKSHOT" --restart on-failure --network "container:$NAME" -v "$HOOKSHOT:/data" "$HOOKSHOT_IMAGE" >/dev/null
    # Host networking: WebRTC's UDP is simplest that way, and both reach
    # Synapse on localhost.
    docker rm -f "$LIVEKIT" "$JWT" >/dev/null 2>&1 || true
    docker run -d --name "$LIVEKIT" --network host livekit/livekit-server:latest --dev --bind 127.0.0.1 >/dev/null
    docker run -d --name "$JWT" --network host \
        -e LIVEKIT_URL=ws://localhost:7880 -e LIVEKIT_KEY=devkey -e LIVEKIT_SECRET=secret \
        -e LIVEKIT_FULL_ACCESS_HOMESERVERS='*' -e LIVEKIT_JWT_BIND=127.0.0.1:8070 \
        -e LIVEKIT_INSECURE_SKIP_VERIFY_TLS=YES_I_KNOW_WHAT_I_AM_DOING \
        ghcr.io/element-hq/lk-jwt-service:latest >/dev/null
    docker rm -f "$POLLS" >/dev/null 2>&1 || true
    docker build -q -t miscord-polls:local "$(dirname "$0")/../box/polls" >/dev/null
    docker run -d --name "$POLLS" --network host -e MISCORD_DOMAIN=localhost -e POLLS_AS_TOKEN="$POLLS_TOKEN" \
        -e SYNAPSE_URL="http://localhost:$PORT" -e POLLS_PORT=8090 -e POLLS_DB=/tmp/polls.db miscord-polls:local >/dev/null
    docker rm -f "$AUTOMOD" >/dev/null 2>&1 || true
    docker build -q -t miscord-automod:local "$(dirname "$0")/../box/automod" >/dev/null
    docker run -d --name "$AUTOMOD" --network "container:$NAME" -e MISCORD_DOMAIN=localhost \
        -e AUTOMOD_AS_TOKEN=test-automod-as-token -e AUTOMOD_HS_TOKEN=test-automod-hs-token \
        -e SYNAPSE_URL=http://localhost:8008 -e AUTOMOD_PORT=8091 miscord-automod:local >/dev/null
    # Workflows look at schedules and forms every second here, not every 30.
    docker rm -f "$WORKFLOWS" >/dev/null 2>&1 || true
    docker build -q -t miscord-workflows:local "$(dirname "$0")/../box/workflows" >/dev/null
    docker run -d --name "$WORKFLOWS" --network "container:$NAME" -e MISCORD_DOMAIN=localhost \
        -e WORKFLOWS_AS_TOKEN=test-workflows-as-token -e WORKFLOWS_HS_TOKEN=test-workflows-hs-token \
        -e SYNAPSE_URL=http://localhost:8008 -e WORKFLOWS_PORT=8093 -e WORKFLOWS_TICK=1 miscord-workflows:local >/dev/null
    docker rm -f "$CALLLINKS" >/dev/null 2>&1 || true
    docker build -q -t miscord-calllinks:local "$(dirname "$0")/../box/calllinks" >/dev/null
    docker run -d --name "$CALLLINKS" --network host -e MISCORD_DOMAIN=localhost \
        -e CALLLINKS_AS_TOKEN=test-calllinks-as-token -e SYNAPSE_URL="http://localhost:$PORT" \
        -e LIVEKIT_KEY=devkey -e LIVEKIT_SECRET=secret -e LIVEKIT_PUBLIC_URL=ws://localhost:7880 \
        -e CALLLINKS_PUBLIC_URL=http://localhost:8092 -e CALLLINKS_PORT=8092 -e CALLLINKS_DB=/tmp/calllinks.db \
        miscord-calllinks:local >/dev/null
    # Invite links, without MAS: links let people in but sign no one up.
    docker rm -f "$INVITES" >/dev/null 2>&1 || true
    docker build -q -t miscord-invites:local "$(dirname "$0")/../box/invites" >/dev/null
    docker run -d --name "$INVITES" --network host -e MISCORD_DOMAIN=localhost \
        -e INVITES_AS_TOKEN=test-invites-as-token -e SYNAPSE_URL="http://localhost:$PORT" \
        -e INVITES_PUBLIC_URL=http://localhost:8094 -e INVITES_PORT=8094 -e INVITES_DB=/tmp/invites.db \
        miscord-invites:local >/dev/null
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
    docker rm -f "$AUTOMOD" "$WORKFLOWS" "$CALLLINKS" "$INVITES" "$WHATSAPP" "$HOOKSHOT" "$NAME" "$LIVEKIT" "$JWT" "$POLLS" >/dev/null 2>&1 || true
    docker volume rm "$NAME" "$WHATSAPP" "$HOOKSHOT" >/dev/null 2>&1 || true
    ;;
*)
    echo "usage: $0 start|stop" >&2
    exit 2
    ;;
esac
