#!/bin/sh
# Checks a running box from outside, as a client would: discovery, sign-in
# through MAS, a room, a call token from the JWT service, LiveKit, TURN and
# push.
# Makes an account named smoke-<random>, locked again at the end.
#
#   ./smoke.sh            # needs curl, jq and openssl
set -eu
cd "$(dirname "$0")"
set -a
. ./.env
set +a

D=$MISCORD_DOMAIN
if [ "$HTTPS_PORT" = 443 ]; then PORT=; else PORT=":$HTTPS_PORT"; fi
TLS_OPTS=
if [ "$TLS" = internal ]; then
    docker compose cp caddy:/data/caddy/pki/authorities/local/root.crt data/caddy-root.crt >/dev/null 2>&1
    # A test name like miscord.test has no DNS: every name goes to this
    # machine, keeping its name for TLS.
    TLS_OPTS="--cacert data/caddy-root.crt --connect-to ::127.0.0.1:"
fi
CURL="curl -fsS --max-time 20 $TLS_OPTS"
# From behind the same router, the domain often leads to the router's own
# address, and many routers don't loop back to the box (no hairpin NAT):
# then every name goes to this machine's Caddy, still checked under its name.
if [ -z "$TLS_OPTS" ] && ! curl -fsS --max-time 8 -o /dev/null "https://$D$PORT/.well-known/matrix/client" 2>/dev/null; then
    echo "Can't reach https://$D$PORT from this machine, so checking through its own Caddy instead."
    echo "That leaves out DNS and the router: from another network, a phone on mobile data say,"
    echo "https://$D$PORT/.well-known/matrix/client should answer too."
    echo
    CURL="$CURL --connect-to ::127.0.0.1:"
    TLS_OPTS="--connect-to ::127.0.0.1:"
    LOCAL=true
fi

failed=0
pass() { printf '  ok    %s\n' "$1"; }
fail() { printf '  FAIL  %s\n' "$1"; failed=1; }
check() { # description, command...
    what=$1; shift
    if out=$("$@" 2>&1); then pass "$what"; else fail "$what: $out"; fi
}

echo "Discovery"
client=$($CURL "https://$D$PORT/.well-known/matrix/client") && pass "client .well-known" || fail "client .well-known"
base=$(printf '%s' "$client" | jq -r '."m.homeserver".base_url')
foci=$(printf '%s' "$client" | jq -r '."org.matrix.msc4143.rtc_foci"[0].livekit_service_url')
check "server .well-known" sh -c "$CURL https://$D$PORT/.well-known/matrix/server | jq -e '.\"m.server\"'"
check "homeserver answers at $base" sh -c "$CURL $base/_matrix/client/versions | jq -e .versions"
check "sign-in is MAS's" sh -c "$CURL $base/_matrix/client/v1/auth_metadata | jq -e '.issuer == \"https://auth.$D$PORT/\"'"
bots=$(printf '%s' "$client" | jq -r '."com.miscord.bots".url')
check "the bots on offer" sh -c "$CURL $bots | jq -e '.bots | type == \"array\"'"
check "MAS's discovery" sh -c "$CURL https://auth.$D$PORT/.well-known/openid-configuration | jq -e .authorization_endpoint"

echo "Account"
user="smoke-$(head -c 4 /dev/urandom | od -An -tx1 | tr -d ' \n')"
password="$(head -c 16 /dev/urandom | od -An -tx1 | tr -d ' \n')"
check "register $user through MAS" docker compose exec -T mas mas-cli manage register-user "$user" --password "$password" --yes --ignore-password-complexity
login=$($CURL -X POST "$base/_matrix/client/v3/login" -H 'Content-Type: application/json' \
    -d "{\"type\":\"m.login.password\",\"identifier\":{\"type\":\"m.id.user\",\"user\":\"$user\"},\"password\":\"$password\",\"initial_device_display_name\":\"smoke test\"}") \
    && pass "password login (MAS's compatibility layer)" || fail "password login"
token=$(printf '%s' "$login" | jq -r .access_token)
device=$(printf '%s' "$login" | jq -r .device_id)
AUTHZ="Authorization: Bearer $token"
check "whoami" sh -c "$CURL -H '$AUTHZ' $base/_matrix/client/v3/account/whoami | jq -e '.user_id == \"@$user:$D\"'"
check "call transports, signed in" sh -c "$CURL -H '$AUTHZ' $base/_matrix/client/unstable/org.matrix.msc4143/rtc/transports | jq -e '.rtc_transports[0].livekit_service_url == \"$foci\"'"
room=$($CURL -X POST -H "$AUTHZ" -H 'Content-Type: application/json' "$base/_matrix/client/v3/createRoom" -d '{"name":"smoke"}' | jq -r .room_id) \
    && pass "create a room" || fail "create a room"

echo "Calls"
openid=$($CURL -X POST -H "$AUTHZ" -H 'Content-Type: application/json' "$base/_matrix/client/v3/user/@$user:$D/openid/request_token" -d '{}')
sfu=$($CURL -X POST -H 'Content-Type: application/json' "$foci/sfu/get" \
    -d "{\"room\":\"$room\",\"openid_token\":$openid,\"device_id\":\"$device\"}") \
    && pass "a call token from the JWT service" || fail "a call token from the JWT service"
check "it points at LiveKit" sh -c "printf '%s' '$sfu' | jq -e '.url == \"wss://rtc.$D$PORT/livekit/sfu\" and (.jwt | length > 0)'"
# Someone not in the room gets no token for its call.
other="$user-x"
docker compose exec -T mas mas-cli manage register-user "$other" --password "$password" --yes --ignore-password-complexity >/dev/null 2>&1
other_token=$($CURL -X POST "$base/_matrix/client/v3/login" -H 'Content-Type: application/json' \
    -d "{\"type\":\"m.login.password\",\"identifier\":{\"type\":\"m.id.user\",\"user\":\"$other\"},\"password\":\"$password\"}" | jq -r .access_token)
other_openid=$($CURL -X POST -H "Authorization: Bearer $other_token" -H 'Content-Type: application/json' "$base/_matrix/client/v3/user/@$other:$D/openid/request_token" -d '{}')
if $CURL -o /dev/null -X POST -H 'Content-Type: application/json' "$foci/sfu/get" \
    -d "{\"room\":\"$room\",\"openid_token\":$other_openid,\"device_id\":\"X\"}" 2>/dev/null; then
    fail "no token for someone outside the room"
else
    pass "no token for someone outside the room"
fi
check "LiveKit answers through Caddy" sh -c "$CURL https://rtc.$D$PORT/livekit/sfu/ | grep -q OK"
if [ "${TURN:-false}" = true ]; then
    # A STUN binding request (no credentials needed) over TLS to turn.$D,
    # which Caddy passes to LiveKit's TURN server: a binding success back.
    if [ "$TLS" = internal ]; then
        TURN_TLS="-connect 127.0.0.1:$HTTPS_PORT -CAfile data/caddy-root.crt"
    elif [ "${LOCAL:-false}" = true ]; then
        TURN_TLS="-connect 127.0.0.1:$HTTPS_PORT"
    else
        TURN_TLS="-connect turn.$D:$HTTPS_PORT"
    fi
    stun=$( (printf '\000\001\000\000\041\022\244\102smoke-binder'; sleep 3) |
        timeout 10 openssl s_client -quiet -no_ign_eof -verify_return_error -servername "turn.$D" $TURN_TLS 2>/dev/null |
        head -c 2 | od -An -tx1 | tr -d ' \n')
    if [ "$stun" = 0101 ]; then pass "TURN over TLS at turn.$D"; else fail "TURN over TLS at turn.$D: got '$stun'"; fi
fi

if [ "${LIVE:-false}" = true ]; then
    echo "Going live"
    live=$($CURL -X POST "https://rtc.$D$PORT/live/stream_key" -d "{\"room_id\":\"$room\",\"openid_token\":$openid}") \
        && pass "a stream key" || fail "a stream key"
    check "it's WHIP, through Caddy" sh -c "printf '%s' '$live' | jq -e '.url == \"https://rtc.$D$PORT/w\" and (.stream_key | length > 0)'"
    if $CURL -o /dev/null -X POST "https://rtc.$D$PORT/live/stream_key" \
        -d "{\"room_id\":\"$room\",\"openid_token\":$other_openid}" 2>/dev/null; then
        fail "no stream key for someone outside the room"
    else
        pass "no stream key for someone outside the room"
    fi
    # A key it doesn't know, which the ingress itself refuses.
    check "the ingress answers WHIP" sh -c "curl -s --max-time 20 $TLS_OPTS \
        -X POST -H 'Content-Type: application/sdp' -H 'Authorization: Bearer x' https://rtc.$D$PORT/w -d x | grep -q 'ingress does not exist'"
    $CURL -o /dev/null -X DELETE "https://rtc.$D$PORT/live/stream_key" -d "{\"room_id\":\"$room\",\"openid_token\":$openid}" || true
fi

if [ "${POLLS:-true}" = true ]; then
    echo "Anonymous polls"
    check "Miscord finds the counter" sh -c "printf '%s' '$client' | jq -e '.\"com.miscord.polls\".url == \"https://matrix.$D$PORT/polls\"'"
    check "the counter answers, through Caddy" sh -c "$CURL https://matrix.$D$PORT/polls/health | grep -q ok"
    poll="\$smoke$(date +%s)"
    check "a poll registered" $CURL -X POST "https://matrix.$D$PORT/polls/register" \
        -d "{\"room_id\":\"$room\",\"event_id\":\"$poll\",\"openid_token\":$openid,\"answers\":[\"a1\",\"a2\"],\"max_selections\":1,\"disclosed\":true}"
    check "a vote counted" sh -c "$CURL -X POST https://matrix.$D$PORT/polls/vote \
        -d '{\"room_id\":\"$room\",\"event_id\":\"$poll\",\"openid_token\":$openid,\"answers\":[\"a2\"]}' | jq -e '.answers.a2 == 1'"
    if $CURL -o /dev/null -X POST "https://matrix.$D$PORT/polls/vote" \
        -d "{\"room_id\":\"$room\",\"event_id\":\"$poll\",\"openid_token\":$other_openid,\"answers\":[\"a1\"]}" 2>/dev/null; then
        fail "no vote from someone outside the room"
    else
        pass "no vote from someone outside the room"
    fi
fi

if [ "${GLITCHTIP:-false}" = true ]; then
    echo "Problem reports"
    check "GlitchTip answers, through Caddy" sh -c "$CURL https://problems.$D$PORT/_health/"
fi

echo "Push"
check "ntfy's Matrix gateway" sh -c "$CURL -X POST -H 'Content-Type: application/json' https://push.$D$PORT/_matrix/push/v1/notify \
    -d '{\"notification\":{\"devices\":[{\"pushkey\":\"https://push.$D$PORT/upsmoke$user?up=1\"}]}}' | jq -e .rejected"

for u in "$user" "$other"; do docker compose exec -T mas mas-cli manage lock-user "$u" >/dev/null 2>&1 || true; done

if [ $failed = 0 ]; then echo "All good."; else echo "Something failed: see above, and docker compose logs."; exit 1; fi
