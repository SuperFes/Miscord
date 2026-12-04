#!/bin/sh
# MAS's admin commands, inside the running box. For example:
#
#   ./manage.sh register-user alice --admin     # asks for a password
#   ./manage.sh issue-user-registration-token   # a one-use invite to register
#   ./manage.sh issue-user-registration-token --usage-limit 20 --expires-in 604800
#   ./manage.sh set-password alice
#   ./manage.sh lock-user spammer
#
# ./manage.sh --help lists them all. And one of the box's own:
#
#   ./manage.sh bot echobot "Echo bot"
#
# makes an account for a bot (maubot's, or one of your own), lifts its rate
# limit and prints its access token. Run again for the same bot, it ends the
# bot's earlier sessions and prints a new token.
set -eu
cd "$(dirname "$0")"

[ "${1:-}" = bot ] || exec docker compose exec mas mas-cli manage "$@"

name=${2:?usage: ./manage.sh bot NAME [DISPLAY NAME]}
display=${3:-$name}
D=$(sed -n 's/^MISCORD_DOMAIN=//p' .env)
mas() { docker compose exec -T mas mas-cli manage "$@" 2>&1; }
token() { grep -o 'mct_[A-Za-z0-9_]*' | head -1; }

tries=0
until mas list-admin-users >/dev/null; do
    tries=$((tries + 1))
    [ $tries -lt 60 ] || { echo "MAS isn't running: docker compose logs mas" >&2; exit 1; }
    sleep 2
done
# Already there, register-user refuses: fine.
mas register-user "$name" --yes --display-name "$display" >/dev/null || true
# Bots send more than the message rate limit allows (a ban in many rooms, a
# burst of replies): an admin token, used once to lift the limit, then its
# session ended and a token without admin rights issued.
admin=$(mas issue-compatibility-token "$name" --yes-i-want-to-grant-synapse-admin-privileges | token)
[ -n "$admin" ] || { echo "couldn't make a token for $name" >&2; exit 1; }
tries=0
until docker compose exec -T synapse curl -sf -X POST -H "Authorization: Bearer $admin" -d '{}' \
    "http://localhost:8008/_synapse/admin/v1/users/@$name:$D/override_ratelimit" >/dev/null; do
    tries=$((tries + 1))
    [ $tries -lt 30 ] || { echo "couldn't lift $name's rate limit" >&2; break; }
    sleep 2
done
mas kill-sessions "$name" >/dev/null
out=$(mas issue-compatibility-token "$name")
access=$(printf '%s\n' "$out" | token)
device=$(printf '%s\n' "$out" | sed -n 's/.*compat_session\.device=\([^ ]*\).*/\1/p' | head -1)
[ -n "$access" ] || { echo "couldn't make a token for $name" >&2; exit 1; }
echo "user_id: @$name:$D"
echo "access_token: $access"
echo "device_id: $device"
