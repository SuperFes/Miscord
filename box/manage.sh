#!/bin/sh
# MAS's admin commands, inside the running box. For example:
#
#   ./manage.sh register-user alice --admin     # pick "Set a password" in its menu, or add -p
#   ./manage.sh issue-user-registration-token   # a one-use invite to register
#   ./manage.sh issue-user-registration-token --usage-limit 20 --expires-in 604800
#   ./manage.sh set-password alice              # asks for the new password
#   ./manage.sh lock-user spammer
#
# ./manage.sh --help lists them all. And one of the box's own:
#
#   ./manage.sh bot echobot "Echo bot"
#
# makes an account for a bot (maubot's, or one of your own), lifts its rate
# limit and prints its access token. Run again for the same bot, it ends the
# bot's earlier sessions and prints a new token. Then
#
#   ./manage.sh offer echobot "Echo bot" "Says back what you say" "!echo hello" 0
#
# offers it to this server's users: Miscord lists it in a server's settings,
# under Bots, to add to channels (with a name, what it does, how to use it,
# and the power level it needs there: 0 to chat, 50 to moderate or keep
# state). ./manage.sh unoffer echobot stops offering it. hookshot and
# AutoMod and Workflows are offered by themselves when they're on.
#
#   ./manage.sh glitchtip-admin
#
# makes an admin for GlitchTip (GLITCHTIP=true), at https://problems.<domain>:
# there, make an organization and a project, whose DSN apps send reports to.
set -eu
cd "$(dirname "$0")"

D=$(sed -n 's/^MISCORD_DOMAIN=//p' .env)

# The bots on offer, data/bots.tsv (name, display name, description, usage,
# level), as the JSON Miscord reads: data/caddy/public/bots.json, which
# Caddy serves and the client .well-known points at.
json() { printf '%s' "$1" | sed 's/\\/\\\\/g; s/"/\\"/g'; }
write_bots() {
    mkdir -p data/caddy/public
    {
        printf '{"bots":['
        sep=
        if grep -q '^HOOKSHOT=true' .env; then
            printf '{"user_id":"@hookshot:%s","name":"Hookshot","description":"Posts what other services send it, by webhook (CI, monitoring, anything that can POST), and new entries of RSS and Atom feeds.","usage":"In Miscord: a channel'"'"'s settings, Webhooks and Feeds. Elsewhere, webhook: send `!hookshot webhook NAME` in the channel, and Hookshot sends you its secret URL privately; feed: `!hookshot feed URL NAME`, checked every ten minutes.","level":50,"api":"/hookshot/widgetapi"}' "$D"
            sep=,
        fi
        if grep -q '^AUTOMOD=true' .env; then
            printf '%s{"user_id":"@automod:%s","name":"AutoMod","description":"Enforces the server'"'"'s rules from its settings, AutoMod and Join gate: blocked words and phrases, links, invites to elsewhere, mass mentions; newcomers agree to the rules before posting. It can'"'"'t read encrypted channels, where only the join gate applies.","usage":"Add it to every channel from the server'"'"'s AutoMod settings, then write the rules there.","level":50}' "$sep" "$D"
            sep=,
        fi
        if grep -q '^WORKFLOWS=true' .env; then
            printf '%s{"user_id":"@workflows:%s","name":"Workflows","description":"Runs the server'"'"'s workflows from its settings: a post when someone joins, a post on a schedule, a form whose answers go to a channel, a game server's status kept in a card, another server's announcements followed.","usage":"Add it to every channel from the server'"'"'s Workflows settings, then make them there. Forms need a channel that isn'"'"'t encrypted.","level":0}' "$sep" "$D"
            sep=,
        fi
        if [ -f data/bots.tsv ]; then
            while IFS="$(printf '\t')" read -r b_name b_display b_description b_usage b_level; do
                [ -n "$b_name" ] || continue
                printf '%s{"user_id":"@%s:%s","name":"%s","description":"%s","usage":"%s","level":%d}' \
                    "$sep" "$b_name" "$D" "$(json "$b_display")" "$(json "$b_description")" "$(json "$b_usage")" "${b_level:-0}"
                sep=,
            done <data/bots.tsv
        fi
        printf ']}\n'
    } >data/caddy/public/bots.json.new
    mv data/caddy/public/bots.json.new data/caddy/public/bots.json
}

case "${1:-}" in
offers)
    write_bots
    exit
    ;;
offer)
    name=${2:?usage: ./manage.sh offer NAME DISPLAY_NAME DESCRIPTION [USAGE] [LEVEL]}
    display=${3:?usage: ./manage.sh offer NAME DISPLAY_NAME DESCRIPTION [USAGE] [LEVEL]}
    description=${4:?usage: ./manage.sh offer NAME DISPLAY_NAME DESCRIPTION [USAGE] [LEVEL]}
    usage=${5:-}
    level=${6:-0}
    case "$level" in *[!0-9]* | "") echo "LEVEL is a number, 0 to 100" >&2; exit 1 ;; esac
    tab=$(printf '\t')
    case "$display$description$usage" in *"$tab"*) echo "no tabs, please" >&2; exit 1 ;; esac
    touch data/bots.tsv
    grep -v "^$name$tab" data/bots.tsv >data/bots.tsv.new || true
    printf '%s\t%s\t%s\t%s\t%s\n' "$name" "$display" "$description" "$usage" "$level" >>data/bots.tsv.new
    mv data/bots.tsv.new data/bots.tsv
    write_bots
    echo "@$name:$D is on offer: Miscord lists it under a server's Bots"
    exit
    ;;
unoffer)
    name=${2:?usage: ./manage.sh unoffer NAME}
    [ -f data/bots.tsv ] && { grep -v "^$name$(printf '\t')" data/bots.tsv >data/bots.tsv.new || true; }
    [ -f data/bots.tsv.new ] && mv data/bots.tsv.new data/bots.tsv
    write_bots
    exit
    ;;
bot) ;;
glitchtip-admin)
    # GlitchTip's first admin (or another), by email; asks for a password.
    exec docker compose exec glitchtip ./manage.py createsuperuser
    ;;
set-password)
    # With only a name, asks for the password, kept out of the shell's history.
    if [ $# -eq 2 ]; then
        printf 'New password for %s: ' "$2"
        stty -echo; read -r pw; stty echo; echo
        exec docker compose exec mas mas-cli manage set-password "$2" "$pw"
    fi
    exec docker compose exec mas mas-cli manage "$@"
    ;;
*) exec docker compose exec mas mas-cli manage "$@" ;;
esac

name=${2:?usage: ./manage.sh bot NAME [DISPLAY NAME]}
display=${3:-$name}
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
