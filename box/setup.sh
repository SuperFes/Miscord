#!/bin/sh
# Writes the box's configuration under data/ from .env: secrets and keys the
# first time (kept after), and every service's config each run, so changing
# .env and running this again (then `docker compose up -d --force-recreate`)
# applies it.
set -eu
cd "$(dirname "$0")"

[ -f .env ] || { echo "no .env: copy .env.example to .env and fill it in" >&2; exit 1; }
set -a
. ./.env
set +a

case "$TLS" in acme | internal) ;; *) echo "TLS must be acme or internal" >&2; exit 1 ;; esac
case "$REGISTRATION" in token | open | closed) ;; *) echo "REGISTRATION must be token, open or closed" >&2; exit 1 ;; esac
[ "$MISCORD_DOMAIN" != example.org ] || { echo "set MISCORD_DOMAIN in .env" >&2; exit 1; }

# The services run as you, so the files below can stay readable only by you.
for var in MISCORD_UID MISCORD_GID; do
    value=$(if [ $var = MISCORD_UID ]; then id -u; else id -g; fi)
    if grep -q "^$var=" .env; then
        sed -i "s/^$var=.*/$var=$value/" .env
    else
        printf '%s=%s\n' $var "$value" >>.env
    fi
done

# Settings added to .env.example since this .env was made, at their defaults.
for var in BOX_SUBNET SMTP_HOST SMTP_PORT SMTP_MODE SMTP_USER SMTP_PASSWORD SMTP_FROM \
    DRAUPNIR_MANAGER DRAUPNIR_IMAGE HOOKSHOT HOOKSHOT_IMAGE MAUBOT MAUBOT_IMAGE REDIS_IMAGE LIVE INGRESS_IMAGE TURN POLLS AUTOMOD WORKFLOWS CALL_LINKS INVITE_LINKS INVITE_SIGNUPS_PER_LINK DISCORD DISCORD_IMAGE SIGNUP SIGNUP_RULES_URL SITE_DOMAIN REDIRECT_DOMAINS CALENDAR PROFILE_LOOKUP LINK_PREVIEWS POLL_NOTIFICATIONS DISAPPEARING_MESSAGES MAX_UPLOAD STREAM_MAX GLITCHTIP GLITCHTIP_KEEP_DAYS GLITCHTIP_IMAGE LOCAL_MEDIA_KEEP REMOTE_MEDIA_KEEP \
    BRIDGES BRIDGES_VERSION TELEGRAM_API_ID TELEGRAM_API_HASH; do
    grep -q "^$var=" .env || grep "^$var=" .env.example >>.env
done
set -a
. ./.env
set +a
case "$SMTP_MODE" in tls | starttls | plain) ;; *) echo "SMTP_MODE must be tls, starttls or plain" >&2; exit 1 ;; esac
case "$HOOKSHOT" in true | false) ;; *) echo "HOOKSHOT must be true or false" >&2; exit 1 ;; esac
case "$MAUBOT" in true | false) ;; *) echo "MAUBOT must be true or false" >&2; exit 1 ;; esac
case "$LIVE" in true | false) ;; *) echo "LIVE must be true or false" >&2; exit 1 ;; esac
case "$TURN" in true | false) ;; *) echo "TURN must be true or false" >&2; exit 1 ;; esac
case "$POLLS" in true | false) ;; *) echo "POLLS must be true or false" >&2; exit 1 ;; esac
case "$AUTOMOD" in true | false) ;; *) echo "AUTOMOD must be true or false" >&2; exit 1 ;; esac
case "$WORKFLOWS" in true | false) ;; *) echo "WORKFLOWS must be true or false" >&2; exit 1 ;; esac
case "$CALL_LINKS" in true | false) ;; *) echo "CALL_LINKS must be true or false" >&2; exit 1 ;; esac
case "$INVITE_LINKS" in true | false) ;; *) echo "INVITE_LINKS must be true or false" >&2; exit 1 ;; esac
printf '%s' "$INVITE_SIGNUPS_PER_LINK" | grep -Eqx '[0-9]{1,4}' || { echo "INVITE_SIGNUPS_PER_LINK must be a number (0: links sign nobody up)" >&2; exit 1; }
case "$DISCORD" in true | false) ;; *) echo "DISCORD must be true or false" >&2; exit 1 ;; esac
case "$SIGNUP" in true | false) ;; *) echo "SIGNUP must be true or false" >&2; exit 1 ;; esac
case "$CALENDAR" in true | false) ;; *) echo "CALENDAR must be true or false" >&2; exit 1 ;; esac
case "$PROFILE_LOOKUP" in rooms | anyone) ;; *) echo "PROFILE_LOOKUP must be rooms or anyone" >&2; exit 1 ;; esac
case "$LINK_PREVIEWS" in true | false) ;; *) echo "LINK_PREVIEWS must be true or false" >&2; exit 1 ;; esac
case "$POLL_NOTIFICATIONS" in true | false) ;; *) echo "POLL_NOTIFICATIONS must be true or false" >&2; exit 1 ;; esac
case "$DISAPPEARING_MESSAGES" in true | false) ;; *) echo "DISAPPEARING_MESSAGES must be true or false" >&2; exit 1 ;; esac
printf '%s' "$MAX_UPLOAD" | grep -Eqx '[1-9][0-9]{0,5}[KMG]' || { echo "MAX_UPLOAD must be a size such as 100M or 2G" >&2; exit 1; }
case "$GLITCHTIP" in true | false) ;; *) echo "GLITCHTIP must be true or false" >&2; exit 1 ;; esac
printf '%s' "$GLITCHTIP_KEEP_DAYS" | grep -Eqx '[1-9][0-9]{0,4}' || { echo "GLITCHTIP_KEEP_DAYS must be a number of days" >&2; exit 1; }
[ -z "$STREAM_MAX" ] || printf '%s' "$STREAM_MAX" | grep -Eqx '[1-9][0-9]{2,3}p[1-9][0-9]{0,2}' ||
    { echo "STREAM_MAX must be empty or a quality such as 1080p60 or 720p30" >&2; exit 1; }
for var in LOCAL_MEDIA_KEEP REMOTE_MEDIA_KEEP; do
    eval "value=\$$var"
    [ -z "$value" ] || printf '%s' "$value" | grep -Eqx '[1-9][0-9]{0,4}[dwy]' ||
        { echo "$var must be empty (kept for good) or a time such as 90d, 8w or 1y" >&2; exit 1; }
done
# Chat apps bridged in, each person signing in to their own from Miscord.
BRIDGES=$(printf '%s' "$BRIDGES" | tr -d ' ' | tr 'A-Z' 'a-z')
for bridge in $(printf '%s' "$BRIDGES" | tr ',' ' '); do
    case "$bridge" in whatsapp | signal | telegram | slack | gmessages) ;; *) echo "BRIDGES can have whatsapp, signal, telegram, slack and gmessages, not $bridge" >&2; exit 1 ;; esac
done
# Where each bridge listens, and what it's called.
bridge_port() { case "$1" in whatsapp) echo 29318 ;; signal) echo 29328 ;; telegram) echo 29317 ;; slack) echo 29335 ;; gmessages) echo 29336 ;; esac; }
bridge_name() { case "$1" in whatsapp) echo WhatsApp ;; signal) echo Signal ;; telegram) echo Telegram ;; slack) echo Slack ;; gmessages) echo "Google Messages" ;; esac; }
has_bridge() { case ",$BRIDGES," in *",$1,"*) return 0 ;; *) return 1 ;; esac; }
! has_bridge telegram || { [ -n "$TELEGRAM_API_ID" ] && [ -n "$TELEGRAM_API_HASH" ]; } ||
    { echo "BRIDGES with telegram needs TELEGRAM_API_ID and TELEGRAM_API_HASH in .env, from https://my.telegram.org/apps" >&2; exit 1; }
[ "$SIGNUP" = false ] || [ "$REGISTRATION" = token ] || { echo "SIGNUP=true needs REGISTRATION=token: the sign-up page takes invite codes" >&2; exit 1; }
[ "$TURN" = false ] || [ "$TLS" = internal ] || [ -n "$ACME_EMAIL" ] ||
    { echo "TURN=true needs ACME_EMAIL in .env: TURN's certificate comes from ZeroSSL, which asks for one (or set TURN=false)" >&2; exit 1; }
case "$DRAUPNIR_MANAGER" in "" | "@"*":$MISCORD_DOMAIN") ;; *) echo "DRAUPNIR_MANAGER must be a Matrix ID on this server, @you:$MISCORD_DOMAIN" >&2; exit 1 ;; esac

# The bots that are on, as compose profiles.
PROFILES=
[ -z "$DRAUPNIR_MANAGER" ] || PROFILES=draupnir
[ "$HOOKSHOT" = false ] || PROFILES=${PROFILES:+$PROFILES,}hookshot
[ "$MAUBOT" = false ] || PROFILES=${PROFILES:+$PROFILES,}maubot
[ "$LIVE" = false ] || PROFILES=${PROFILES:+$PROFILES,}live
[ "$POLLS" = false ] || PROFILES=${PROFILES:+$PROFILES,}polls
[ "$AUTOMOD" = false ] || PROFILES=${PROFILES:+$PROFILES,}automod
[ "$WORKFLOWS" = false ] || PROFILES=${PROFILES:+$PROFILES,}workflows
[ "$CALL_LINKS" = false ] || PROFILES=${PROFILES:+$PROFILES,}calllinks
[ "$INVITE_LINKS" = false ] || PROFILES=${PROFILES:+$PROFILES,}invites
[ "$GLITCHTIP" != true ] || PROFILES=${PROFILES:+$PROFILES,}glitchtip
[ "$DISCORD" = false ] || PROFILES=${PROFILES:+$PROFILES,}discord
[ "$SIGNUP" = false ] || PROFILES=${PROFILES:+$PROFILES,}signup
[ "$CALENDAR" = false ] || PROFILES=${PROFILES:+$PROFILES,}calendar
[ -z "$BRIDGES" ] || PROFILES=${PROFILES:+$PROFILES,}$BRIDGES
if grep -q '^COMPOSE_PROFILES=' .env; then
    sed -i "s/^COMPOSE_PROFILES=.*/COMPOSE_PROFILES=$PROFILES/" .env
else
    printf 'COMPOSE_PROFILES=%s\n' "$PROFILES" >>.env
fi

umask 077
mkdir -p data/synapse/media_store data/mas data/livekit data/ntfy/cache data/caddy data/draupnir/config data/hookshot data/redis data/maubot data/live data/polls data/automod data/workflows data/calllinks data/invites data/discord data/discordsetup data/keysigner data/signup data/calendar data/glitchtip/uploads
for bridge in $(printf '%s' "$BRIDGES" | tr ',' ' '); do mkdir -p "data/$bridge"; done

random() { head -c 32 /dev/urandom | od -An -tx1 | tr -d ' \n'; }

if [ ! -f data/secrets.env ]; then
    cat >data/secrets.env <<EOF
POSTGRES_PASSWORD=$(random)
SYNAPSE_DB_PASSWORD=$(random)
MAS_DB_PASSWORD=$(random)
MAS_SYNAPSE_SECRET=$(random)
SYNAPSE_MACAROON=$(random)
SYNAPSE_FORM_SECRET=$(random)
LK_JWT_AS_TOKEN=$(random)
LK_JWT_HS_TOKEN=$(random)
HOOKSHOT_AS_TOKEN=$(random)
HOOKSHOT_HS_TOKEN=$(random)
MAUBOT_PASSWORD=$(random)
MAUBOT_SECRET=$(random)
MAUBOT_PICKLE_KEY=$(random)
DRAUPNIR_ANTISPAM_TOKEN=$(random)
LIVE_AS_TOKEN=$(random)
LIVE_HS_TOKEN=$(random)
POLLS_AS_TOKEN=$(random)
POLLS_HS_TOKEN=$(random)
AUTOMOD_AS_TOKEN=$(random)
AUTOMOD_HS_TOKEN=$(random)
WORKFLOWS_AS_TOKEN=$(random)
WORKFLOWS_HS_TOKEN=$(random)
CALLLINKS_AS_TOKEN=$(random)
CALLLINKS_HS_TOKEN=$(random)
INVITES_AS_TOKEN=$(random)
INVITES_HS_TOKEN=$(random)
INVITES_MAS_SECRET=$(random)
DISCORD_AS_TOKEN=$(random)
DISCORD_HS_TOKEN=$(random)
DISCORD_PROVISIONING_SECRET=$(random)
DISCORD_AVATAR_KEY=$(random)
DISCORDSETUP_MAS_SECRET=$(random)
LIVEKIT_KEY=miscord
LIVEKIT_SECRET=$(random)
EOF
fi
. ./data/secrets.env
# Secrets added since this secrets.env was made.
for var in LK_JWT_AS_TOKEN LK_JWT_HS_TOKEN HOOKSHOT_AS_TOKEN HOOKSHOT_HS_TOKEN \
    MAUBOT_PASSWORD MAUBOT_SECRET MAUBOT_PICKLE_KEY DRAUPNIR_ANTISPAM_TOKEN \
    LIVE_AS_TOKEN LIVE_HS_TOKEN POLLS_AS_TOKEN POLLS_HS_TOKEN AUTOMOD_AS_TOKEN AUTOMOD_HS_TOKEN \
    WORKFLOWS_AS_TOKEN WORKFLOWS_HS_TOKEN CALLLINKS_AS_TOKEN CALLLINKS_HS_TOKEN INVITES_AS_TOKEN INVITES_HS_TOKEN INVITES_MAS_SECRET DISCORD_AS_TOKEN DISCORD_HS_TOKEN DISCORD_PROVISIONING_SECRET DISCORD_AVATAR_KEY \
    DISCORDSETUP_MAS_SECRET SIGNUP_MAS_SECRET SIGNUP_ALTCHA_KEY CALENDAR_MAS_SECRET DOUBLEPUPPET_AS_TOKEN \
    WHATSAPP_AS_TOKEN WHATSAPP_HS_TOKEN WHATSAPP_PROVISIONING_SECRET WHATSAPP_PICKLE_KEY \
    SIGNAL_AS_TOKEN SIGNAL_HS_TOKEN SIGNAL_PROVISIONING_SECRET SIGNAL_PICKLE_KEY \
    TELEGRAM_AS_TOKEN TELEGRAM_HS_TOKEN TELEGRAM_PROVISIONING_SECRET TELEGRAM_PICKLE_KEY \
    SLACK_AS_TOKEN SLACK_HS_TOKEN SLACK_PROVISIONING_SECRET SLACK_PICKLE_KEY \
    GMESSAGES_AS_TOKEN GMESSAGES_HS_TOKEN GMESSAGES_PROVISIONING_SECRET GMESSAGES_PICKLE_KEY GLITCHTIP_DB_PASSWORD GLITCHTIP_SECRET_KEY; do
    grep -q "^$var=" data/secrets.env || printf '%s=%s\n' $var "$(random)" >>data/secrets.env
done
. ./data/secrets.env
# The sign-up page's own key (Laravel's: 32 bytes, base64).
grep -q '^SIGNUP_APP_KEY=' data/secrets.env ||
    printf 'SIGNUP_APP_KEY=base64:%s\n' "$(head -c 32 /dev/urandom | base64)" >>data/secrets.env
. ./data/secrets.env

# Checked, as an empty key (a failed pull) would otherwise stay, and Synapse
# refuse to start over it.
if [ ! -s data/synapse/signing.key ]; then
    docker run --rm -q --entrypoint generate_signing_key "$SYNAPSE_IMAGE" >data/synapse/signing.key
    grep -q '^ed25519 ' data/synapse/signing.key ||
        { echo "couldn't make Synapse's signing key" >&2; rm -f data/synapse/signing.key; exit 1; }
fi
# MAS's signing keys and encryption secret, from its own generator.
if [ ! -f data/mas/secrets.yaml ]; then
    docker run --rm -q "$MAS_IMAGE" config generate 2>/dev/null |
        awk '/^secrets:/ {on = 1} /^[a-z_]+:/ && !/^secrets:/ {on = 0} on' >data/mas/secrets.yaml
    grep -q '^  keys:' data/mas/secrets.yaml || { echo "couldn't make MAS's keys" >&2; rm data/mas/secrets.yaml; exit 1; }
fi

D=$MISCORD_DOMAIN
if [ "$HTTPS_PORT" = 443 ]; then PORT=; else PORT=":$HTTPS_PORT"; fi
HOMESERVER="https://matrix.$D$PORT"
AUTH="https://auth.$D$PORT"
JWT="https://rtc.$D$PORT/livekit/jwt"

# Synapse.
cat >data/synapse/homeserver.yaml <<EOF
server_name: "$D"
public_baseurl: "$HOMESERVER/"
pid_file: /data/homeserver.pid
signing_key_path: /data/signing.key
log_config: /data/log.config
media_store_path: /data/media_store
report_stats: false
suppress_key_server_warning: true
macaroon_secret_key: "$SYNAPSE_MACAROON"
form_secret: "$SYNAPSE_FORM_SECRET"

listeners:
  - port: 8008
    type: http
    tls: false
    x_forwarded: true
    bind_addresses: ['0.0.0.0']
    resources: [{names: [client, federation], compress: false}]

database:
  name: psycopg2
  args:
    user: synapse
    password: "$SYNAPSE_DB_PASSWORD"
    dbname: synapse
    host: postgres
    cp_min: 5
    cp_max: 10

# Accounts, sign-in and sessions are MAS's.
matrix_authentication_service:
  enabled: true
  endpoint: http://mas:8080/
  secret: "$MAS_SYNAPSE_SECRET"

# Synapse won't send to private addresses, but ntfy's address (push.$D, from
# inside the box) is one: allow the box's own network.
ip_range_whitelist: ["$BOX_SUBNET"]

max_upload_size: $MAX_UPLOAD
# How long media is kept: what's uploaded here, and other servers' that's
# been fetched for people here (fetched again if it's asked for later).
# Unset keeps it for good.
media_retention:
  local_media_lifetime: ${LOCAL_MEDIA_KEEP:-null}
  remote_media_lifetime: ${REMOTE_MEDIA_KEEP:-null}
# Disappearing messages: one that says when it goes (MSC2228's field) is
# taken off the server then, even with its sender away. Only where the
# server can read when: not in encrypted channels, where the sender's app
# deletes it instead.
enable_ephemeral_messages: $DISAPPEARING_MESSAGES
# Link cards: Synapse fetches a linked page for its title, description and
# picture, so the site sees the server, not the reader. Never addresses
# inside the box or on its network, so a link can't make the server probe
# them. Miscord doesn't ask in encrypted channels unless the reader chose to.
# LINK_PREVIEWS=false turns it off.
url_preview_enabled: $LINK_PREVIEWS
url_preview_ip_range_blacklist:
  - "127.0.0.0/8"
  - "10.0.0.0/8"
  - "172.16.0.0/12"
  - "192.168.0.0/16"
  - "100.64.0.0/10"
  - "192.0.0.0/24"
  - "169.254.0.0/16"
  - "192.88.99.0/24"
  - "198.18.0.0/15"
  - "192.0.2.0/24"
  - "198.51.100.0/24"
  - "203.0.113.0/24"
  - "224.0.0.0/4"
  - "0.0.0.0/8"
  - "::1/128"
  - "fe80::/10"
  - "fc00::/7"
  - "2001:db8::/32"
  - "ff00::/8"
  - "fec0::/10"
url_preview_accept_language: ["en;q=0.9", "*;q=0.5"]
# Anyone may list a server in the directory, and find anyone on the
# homeserver to message (a fresh account shares no rooms with anyone yet).
room_list_publication_rules: [{action: allow}]
user_directory: {enabled: true, search_all_users: true}
# Profiles (and what's on them: status, what's playing) only for people
# who share a room, signed in; or anyone's, with PROFILE_LOOKUP=anyone.
require_auth_for_profile_requests: $([ "$PROFILE_LOOKUP" = rooms ] && echo true || echo false)
limit_profile_requests_to_users_who_share_rooms: $([ "$PROFILE_LOOKUP" = rooms ] && echo true || echo false)

# Calls (MatrixRTC): LiveKit as the focus, and delayed events so a crashed
# client's membership goes away; delayed events also send messages later,
# up to a month ahead. Calls send a burst of state and keys on
# joining, more than the default limits allow. The JWT service is an
# application service: Synapse vouches for room membership to it (MSC4502),
# passes it /rtc/livekit requests (MSC4512), and lets it send the leave
# a dropped participant scheduled.
app_service_config_files: [/data/lk-jwt.yaml$([ "$HOOKSHOT" = false ] || echo ', /data/hookshot.yaml')$([ "$LIVE" = false ] || echo ', /data/live.yaml')$([ "$POLLS" = false ] || echo ', /data/polls.yaml')$([ "$AUTOMOD" = false ] || echo ', /data/automod.yaml')$([ "$WORKFLOWS" = false ] || echo ', /data/workflows.yaml')$([ "$CALL_LINKS" = false ] || echo ', /data/calllinks.yaml')$([ "$INVITE_LINKS" = false ] || echo ', /data/invites.yaml')$([ "$DISCORD" = false ] || echo ', /data/discord.yaml')$(for b in $(printf '%s' "$BRIDGES" | tr ',' ' '); do printf ', /data/%s.yaml' "$b"; done)$([ -z "$BRIDGES" ] || echo ', /data/doublepuppet.yaml')]
matrix_rtc:
  transports: [{type: livekit, livekit_service_url: "$JWT"}]
max_event_delay_duration: 30d
rc_message: {per_second: 0.5, burst_count: 30}
# Making a server from a template makes a room for it and each of its
# categories and channels, and bringing a Discord server over one for each
# of its; Synapse's own default (10, then one a minute) stops either part way.
rc_room_creation: {per_second: 0.5, burst_count: 60}
rc_delayed_event_mgmt: {per_second: 1, burst_count: 20}
# Presence is limited per person, not per device: Synapse's default (one
# every ten seconds) turns away a phone saying "away" when a desktop just
# said "online", and each device repeats it as it comes and goes.
rc_presence: {per_user: {per_second: 1, burst_count: 10}}

experimental_features:
  msc4140_enabled: true   # delayed events
  msc4143_enabled: true   # MatrixRTC's /rtc/transports
  msc4108_enabled: true   # signing in with a QR code
  msc4306_enabled: true   # thread subscriptions
  msc3881_enabled: true   # a session's pusher switched off remotely
  msc4133_enabled: true   # custom profile fields
  msc3381_polls_enabled: $POLL_NOTIFICATIONS  # polls notify (MSC3930's push rules)
  msc4502_enabled: true   # the JWT service's membership checks
  msc4512_enabled: true   # requests proxied to the JWT service
  msc3814_enabled: true   # dehydrated devices: keys kept while every session is off
  msc4155_enabled: true   # invite filtering: only people and servers allowed
  # For bots that encrypt as an application service (hookshot, the Discord
  # bridge): to-device
  # messages, device lists and one-time key counts sent to them.
  msc2409_to_device_messages_enabled: true
  msc3202_transaction_extensions: true
EOF
# Draupnir's module: Synapse asks Draupnir about each invite, and tells it
# about joins and events (for its room takedowns). If Draupnir is down,
# everything goes through.
if [ -n "$DRAUPNIR_MANAGER" ]; then
    cat >>data/synapse/homeserver.yaml <<EOF

modules:
  - module: synapse_http_antispam.HTTPAntispam
    config:
      base_url: http://draupnir:8080/api/1/spam_check
      authorization: "$DRAUPNIR_ANTISPAM_TOKEN"
      enabled_callbacks: [user_may_invite, user_may_join_room, check_event_for_spam]
      fail_open: {user_may_invite: true, user_may_join_room: true, check_event_for_spam: true}
      async: {user_may_join_room: true, check_event_for_spam: true}
EOF
fi
# Synapse's image: SYNAPSE_IMAGE with the module (synapse/Dockerfile).
docker compose build -q synapse >/dev/null 2>&1 || { echo "couldn't build Synapse's image: docker compose build synapse" >&2; exit 1; }
# And Caddy with caddy-l4, for TURN over TLS on 443 (built either way).
docker compose build -q caddy >/dev/null 2>&1 || { echo "couldn't build Caddy's image: docker compose build caddy" >&2; exit 1; }
cat >data/synapse/lk-jwt.yaml <<EOF
id: lk-jwt-service
as_token: "$LK_JWT_AS_TOKEN"
hs_token: "$LK_JWT_HS_TOKEN"
sender_localpart: _lk_jwt_service
namespaces:
  users: [{exclusive: false, regex: '.*'}]
url: null
rate_limited: false
io.element.msc4502.scopes: ["urn:matrix:client:io.element.msc4502:rooms:is_joined"]
io.element.msc4512.proxy_prefix: rtc/livekit
io.element.msc4512.proxy_url: http://lk-jwt:8080
EOF
cat >data/synapse/log.config <<'EOF'
version: 1
formatters:
  precise: {format: '%(asctime)s - %(name)s - %(lineno)d - %(levelname)s - %(message)s'}
handlers:
  console: {class: logging.StreamHandler, formatter: precise}
loggers:
  synapse.storage.SQL: {level: WARNING}
root: {level: INFO, handlers: [console]}
disable_existing_loggers: false
EOF

# MAS.
# The Discord bridge's guide, as a client of MAS's admin API (a fixed ULID).
DISCORDSETUP_MAS_CLIENT=0000000000000000000D1SC0RD
# The sign-up page, the same way.
SIGNUP_MAS_CLIENT=0000000000000000000000S1GN
# The calendar feeds, the same way.
CALENDAR_MAS_CLIENT=000000000000000000000CA1EN
# Invite links, the same way: each link's own registration token.
INVITES_MAS_CLIENT=00000000000000000000NV1TES
ADMIN_API=false
{ [ "$DISCORD" = false ] && [ "$SIGNUP" = false ] && [ "$CALENDAR" = false ] && [ "$INVITE_LINKS" = false ]; } || ADMIN_API=true
FROM=${SMTP_FROM:-noreply@$D}
# The SMTP password in a file of its own, out of the config.
printf '%s' "$SMTP_PASSWORD" >data/mas/smtp-password
case "$REGISTRATION" in
token) REGISTER=true TOKEN=true ;;
open) REGISTER=true TOKEN=false ;;
closed) REGISTER=false TOKEN=false ;;
esac
{
    cat <<EOF
http:
  public_base: "$AUTH/"
  issuer: "$AUTH/"
  listeners:
    - name: web
      resources: [{name: discovery}, {name: human}, {name: oauth}, {name: compat}, {name: graphql}, {name: assets}]
      binds: [{address: '[::]:8080'}]
    - name: internal
      resources: [{name: health}$([ "$ADMIN_API" = false ] || echo ', {name: adminapi}')]
      binds: [{address: '[::]:8081'}]
  trusted_proxies: [172.16.0.0/12, 192.168.0.0/16, 10.0.0.0/8, fd00::/8]
database:
  uri: "postgresql://mas:$MAS_DB_PASSWORD@postgres/mas"
matrix:
  kind: synapse
  homeserver: "$D"
  endpoint: http://synapse:8008/
  secret: "$MAS_SYNAPSE_SECRET"
passwords:
  enabled: true
  minimum_complexity: 3
EOF
    if [ -n "$SMTP_HOST" ]; then
        # Signing up confirms an address, and forgotten passwords are reset
        # by email.
        cat <<EOF
email:
  from: '"Miscord" <$FROM>'
  reply_to: '"Miscord" <$FROM>'
  transport: smtp
  mode: $SMTP_MODE
  hostname: "$SMTP_HOST"
  port: $SMTP_PORT
EOF
        if [ -n "$SMTP_USER" ]; then
            printf '  username: "%s"\n  password_file: /config/smtp-password\n' "$SMTP_USER"
        fi
        EMAIL=true
    else
        # No email: signing up doesn't ask for an address, and an admin
        # resets passwords (./manage.sh set-password).
        cat <<EOF
email:
  from: '"Miscord" <$FROM>'
  reply_to: '"Miscord" <$FROM>'
  transport: blackhole
EOF
        EMAIL=false
    fi
    cat <<EOF
account:
  password_registration_enabled: $REGISTER
  password_registration_token_required: $TOKEN
  password_registration_email_required: $EMAIL
  password_recovery_enabled: $EMAIL
  email_change_allowed: $EMAIL
EOF
    if [ "$ADMIN_API" = true ]; then
        # The Discord bridge's guide hands each Discord person a registration
        # token of their own, and the sign-up page makes accounts from them,
        # both through MAS's admin API (on the internal listener only).
        echo "clients:"
        if [ "$DISCORD" = true ]; then
            cat <<EOF
  - client_id: $DISCORDSETUP_MAS_CLIENT
    client_auth_method: client_secret_basic
    client_secret: "$DISCORDSETUP_MAS_SECRET"
EOF
        fi
        if [ "$CALENDAR" = true ]; then
            cat <<EOF
  - client_id: $CALENDAR_MAS_CLIENT
    client_auth_method: client_secret_basic
    client_secret: "$CALENDAR_MAS_SECRET"
EOF
        fi
        if [ "$INVITE_LINKS" = true ]; then
            cat <<EOF
  - client_id: $INVITES_MAS_CLIENT
    client_auth_method: client_secret_basic
    client_secret: "$INVITES_MAS_SECRET"
EOF
        fi
        if [ "$SIGNUP" = true ]; then
            cat <<EOF
  - client_id: $SIGNUP_MAS_CLIENT
    client_auth_method: client_secret_basic
    client_secret: "$SIGNUP_MAS_SECRET"
EOF
        fi
        ADMINS=
        [ "$DISCORD" = false ] || ADMINS=$DISCORDSETUP_MAS_CLIENT
        [ "$SIGNUP" = false ] || ADMINS=${ADMINS:+$ADMINS, }$SIGNUP_MAS_CLIENT
        [ "$CALENDAR" = false ] || ADMINS=${ADMINS:+$ADMINS, }$CALENDAR_MAS_CLIENT
        [ "$INVITE_LINKS" = false ] || ADMINS=${ADMINS:+$ADMINS, }$INVITES_MAS_CLIENT
        cat <<EOF
policy:
  data:
    admin_clients: [$ADMINS]
EOF
    fi
    cat data/mas/secrets.yaml
} >data/mas/config.yaml

# LiveKit and its JWT service.
{
    cat <<EOF
port: 7880
rtc:
  tcp_port: $LIVEKIT_TCP_PORT
  udp_port: $LIVEKIT_UDP_PORT
EOF
    if [ -n "$LIVEKIT_NODE_IP" ]; then
        echo "  node_ip: $LIVEKIT_NODE_IP"
    else
        echo "  use_external_ip: true"
    fi
    cat <<EOF
keys:
  $LIVEKIT_KEY: $LIVEKIT_SECRET
# Rooms are the JWT service's to make, for this homeserver's users only.
room: {auto_create: false}
# Who leaves, so the JWT service can send their delayed leave at once.
webhook:
  api_key: $LIVEKIT_KEY
  urls: [http://lk-jwt:8080/sfu_webhook]
logging: {level: info}
EOF
    # Going live: LiveKit reaches its ingress through Redis.
    if [ "$LIVE" = true ]; then
        cat <<EOF
redis: {address: "redis:6379", db: 1}
ingress:
  whip_base_url: https://rtc.$D$PORT/w
EOF
    fi
    # TURN over TLS on 443, for networks that only let HTTPS out: Caddy
    # takes the TLS for turn.$D and passes what's inside here, with the
    # caller's address in a PROXY header. LiveKit offers it to every caller
    # as turns:turn.$D:443, used only when nothing more direct gets through.
    # Relays only reach LiveKit's own media ports, on this host.
    if [ "$TURN" = true ]; then
        cat <<EOF
turn:
  enabled: true
  domain: turn.$D
  tls_port: 5349
  external_tls: true
  proxy_protocol: true
  proxy_protocol_trusted_cidrs: ["$BOX_SUBNET"]
EOF
    fi
} >data/livekit/livekit.yaml

# Going live: the ingress, which takes WHIP from OBS, and the stream-key
# service, an application service so Synapse tells it who's in a room
# (MSC4502), as the JWT service. Not transcoding, the ingress hands each
# stream to LiveKit's own WHIP, so the media takes LiveKit's ports; its own
# WebRTC settings (for transcoded streams) go unused.
if [ "$LIVE" = true ]; then
    cat >data/live/ingress.yaml <<EOF
api_key: $LIVEKIT_KEY
api_secret: $LIVEKIT_SECRET
ws_url: ws://livekit:7880
redis: {address: "redis:6379", db: 1}
whip_port: 8080
health_port: 8081
logging: {level: info}
# What a stream costs, in CPU cores, for its limit on how many it takes:
# LiveKit's own figures (a stream passed through costs next to nothing).
cpu_cost: {rtmp_cpu_cost: 2, whip_cpu_cost: 2, whip_bypass_transcoding_cpu_cost: 0.1, url_cpu_cost: 2}
rtc_config: {udp_port: 7885, node_ip: 127.0.0.1}
EOF
    cat >data/live/live.env <<EOF
MISCORD_DOMAIN=$D
LIVE_AS_TOKEN=$LIVE_AS_TOKEN
LIVEKIT_KEY=$LIVEKIT_KEY
LIVEKIT_SECRET=$LIVEKIT_SECRET
EOF
    cat >data/synapse/live.yaml <<EOF
id: miscord-live
as_token: "$LIVE_AS_TOKEN"
hs_token: "$LIVE_HS_TOKEN"
sender_localpart: _miscord_live
namespaces: {users: [], rooms: [], aliases: []}
url: null
rate_limited: false
io.element.msc4502.scopes: ["urn:matrix:client:io.element.msc4502:rooms:is_joined"]
EOF
    docker compose build -q live >/dev/null 2>&1 || { echo "couldn't build the stream-key service: docker compose build live" >&2; exit 1; }
else
    rm -f data/synapse/live.yaml
fi

# Anonymous polls: votes counted by a service of their own (polls.py), not
# in the rooms' history. An application service only so Synapse tells it
# who's in a room (MSC4502).
if [ "$POLLS" = true ]; then
    cat >data/polls/polls.env <<EOF
MISCORD_DOMAIN=$D
POLLS_AS_TOKEN=$POLLS_AS_TOKEN
EOF
    cat >data/synapse/polls.yaml <<EOF
id: miscord-polls
as_token: "$POLLS_AS_TOKEN"
hs_token: "$POLLS_HS_TOKEN"
sender_localpart: _miscord_polls
namespaces: {users: [], rooms: [], aliases: []}
url: null
rate_limited: false
io.element.msc4502.scopes: ["urn:matrix:client:io.element.msc4502:rooms:is_joined"]
EOF
    docker compose build -q polls >/dev/null 2>&1 || { echo "couldn't build the polls service: docker compose build polls" >&2; exit 1; }
else
    rm -f data/synapse/polls.yaml
fi

# AutoMod: a server's rules enforced by a bot of the box (automod.py), which
# Miscord adds to the server as moderator. An application service: Synapse
# passes it the events of rooms it's in.
if [ "$AUTOMOD" = true ]; then
    cat >data/automod/automod.env <<EOF
MISCORD_DOMAIN=$D
AUTOMOD_AS_TOKEN=$AUTOMOD_AS_TOKEN
AUTOMOD_HS_TOKEN=$AUTOMOD_HS_TOKEN
EOF
    cat >data/synapse/automod.yaml <<EOF
id: miscord-automod
as_token: "$AUTOMOD_AS_TOKEN"
hs_token: "$AUTOMOD_HS_TOKEN"
sender_localpart: automod
namespaces: {users: [{exclusive: true, regex: '@automod:$(printf '%s' "$D" | sed 's/[.]/\\./g')'}], rooms: [], aliases: []}
url: http://automod:8080
rate_limited: false
EOF
    docker compose build -q automod >/dev/null 2>&1 || { echo "couldn't build AutoMod: docker compose build automod" >&2; exit 1; }
else
    rm -f data/synapse/automod.yaml
fi

# Workflows: a server's automations, run by a bot of the box (workflows.py):
# posts when someone joins, on a schedule, and a form's answers. Miscord adds
# it to the server from its Workflows settings. An application service.
if [ "$WORKFLOWS" = true ]; then
    cat >data/workflows/workflows.env <<EOF
MISCORD_DOMAIN=$D
WORKFLOWS_AS_TOKEN=$WORKFLOWS_AS_TOKEN
WORKFLOWS_HS_TOKEN=$WORKFLOWS_HS_TOKEN
EOF
    cat >data/synapse/workflows.yaml <<EOF
id: miscord-workflows
as_token: "$WORKFLOWS_AS_TOKEN"
hs_token: "$WORKFLOWS_HS_TOKEN"
sender_localpart: workflows
namespaces: {users: [{exclusive: true, regex: '@workflows:$(printf '%s' "$D" | sed 's/[.]/\\./g')'}], rooms: [], aliases: []}
url: http://workflows:8080
rate_limited: false
EOF
    docker compose build -q workflows >/dev/null 2>&1 || { echo "couldn't build Workflows: docker compose build workflows" >&2; exit 1; }
else
    rm -f data/synapse/workflows.yaml
fi

# Call links: a guest's page and LiveKit tokens for one call (calllinks.py).
# An application service only so Synapse tells it who's in a room (MSC4502).
if [ "$CALL_LINKS" = true ]; then
    cat >data/calllinks/calllinks.env <<EOF
MISCORD_DOMAIN=$D
CALLLINKS_AS_TOKEN=$CALLLINKS_AS_TOKEN
LIVEKIT_KEY=$LIVEKIT_KEY
LIVEKIT_SECRET=$LIVEKIT_SECRET
LIVEKIT_PUBLIC_URL=wss://rtc.$D$PORT/livekit/sfu
CALLLINKS_PUBLIC_URL=https://rtc.$D$PORT
EOF
    cat >data/synapse/calllinks.yaml <<EOF
id: miscord-calllinks
as_token: "$CALLLINKS_AS_TOKEN"
hs_token: "$CALLLINKS_HS_TOKEN"
sender_localpart: _miscord_calllinks
namespaces: {users: [], rooms: [], aliases: []}
url: null
rate_limited: false
io.element.msc4502.scopes: ["urn:matrix:client:io.element.msc4502:rooms:is_joined"]
EOF
    docker compose build -q calllinks >/dev/null 2>&1 || { echo "couldn't build call links: docker compose build calllinks" >&2; exit 1; }
else
    rm -f data/synapse/calllinks.yaml
fi

# Invite links (invites/invites.py): links to a server that let anyone in,
# each with a registration token of its own from MAS's admin API. Its bot
# joins a server when its first link is made, and invites whoever uses one.
if [ "$INVITE_LINKS" = true ]; then
    cat >data/invites/invites.env <<EOF
MISCORD_DOMAIN=$D
INVITES_AS_TOKEN=$INVITES_AS_TOKEN
INVITES_BOT=@_miscord_invites:$D
INVITES_PUBLIC_URL=$HOMESERVER
REGISTRATION=$REGISTRATION
INVITE_SIGNUPS_PER_LINK=$INVITE_SIGNUPS_PER_LINK
SIGNUP_URL=$([ "$SIGNUP" = false ] || printf 'https://%s%s/signup' "${SITE_DOMAIN:-$D}" "$PORT")
SITE_URL=$([ "$SIGNUP" = false ] || printf 'https://%s%s' "${SITE_DOMAIN:-$D}" "$PORT")
MAS_URL=http://mas:8080
MAS_ADMIN_URL=http://mas:8081
MAS_CLIENT_ID=$INVITES_MAS_CLIENT
MAS_CLIENT_SECRET=$INVITES_MAS_SECRET
EOF
    chmod 600 data/invites/invites.env
    cat >data/synapse/invites.yaml <<EOF
id: miscord-invites
as_token: "$INVITES_AS_TOKEN"
hs_token: "$INVITES_HS_TOKEN"
sender_localpart: _miscord_invites
namespaces: {users: [], rooms: [], aliases: []}
url: null
rate_limited: false
EOF
    docker compose build -q invites >/dev/null 2>&1 || { echo "couldn't build invite links: docker compose build invites" >&2; exit 1; }
else
    rm -f data/synapse/invites.yaml
fi
{
    cat <<EOF
LIVEKIT_URL=wss://rtc.$D$PORT/livekit/sfu
LIVEKIT_KEY=$LIVEKIT_KEY
LIVEKIT_SECRET=$LIVEKIT_SECRET
LIVEKIT_FULL_ACCESS_HOMESERVERS=$D
LIVEKIT_JWT_BIND=:8080
LIVEKIT_AS_TOKEN=$LK_JWT_AS_TOKEN
LIVEKIT_HS_TOKEN=$LK_JWT_HS_TOKEN
LIVEKIT_HS_SERVER_NAME=$D
LIVEKIT_SANITY_CHECK_INTERVAL_SECONDS=60
EOF
    # Caddy's own CA isn't one the JWT service trusts.
    [ "$TLS" = acme ] || echo LIVEKIT_INSECURE_SKIP_VERIFY_TLS=YES_I_KNOW_WHAT_I_AM_DOING
} >data/lk-jwt.env

# ntfy, for UnifiedPush: Synapse sends pushes to its Matrix gateway, phones
# hold a connection to it.
cat >data/ntfy/server.yml <<EOF
base-url: "https://push.$D$PORT"
listen-http: ":8080"
behind-proxy: true
cache-file: /var/cache/ntfy/cache.db
cache-duration: 12h
web-root: disable
EOF

# Caddy: certificates, discovery (.well-known) and routing.
# The website on a domain of its own, or on the server's name.
SITE_HOST=${SITE_DOMAIN:-$D}
if [ "$SIGNUP" = true ] && [ "$SITE_HOST" != "$D" ]; then
    # Matrix stays at the server's name; anyone visiting it goes to the site.
    SITE_ROOT="	handle {
		redir https://$SITE_HOST$PORT{uri}
	}"
elif [ "$SIGNUP" = true ]; then
    SITE_ROOT='	# The front page and signing up with an invite (signup/).
	handle {
		reverse_proxy signup:8080
	}'
else
    SITE_ROOT="	handle {
		respond \"A Miscord server: sign in as @you:$D\"
	}"
fi
LIVE_ROUTE=
if [ "$LIVE" = true ]; then
    LIVE_ROUTE='
	# Going live: stream keys, and WHIP from OBS to the ingress.
	handle /live/* {
		reverse_proxy live:8080
	}
	@whip path /w /w/*
	handle @whip {
		reverse_proxy ingress:8080
	}'
fi
MAUBOT_ROUTE=
if [ "$MAUBOT" = true ]; then
    MAUBOT_ROUTE='
	# maubot: its page, its API and the web endpoints of its plugins.
	handle /_matrix/maubot* {
		reverse_proxy maubot:29316
	}'
fi
CALLLINKS_ROUTE=
if [ "$CALL_LINKS" = true ]; then
    CALLLINKS_ROUTE='
	# Call links: making them, and the guest'"'"'s page.
	@calllinks path /calllinks/* /call /call/*
	handle @calllinks {
		reverse_proxy calllinks:8080
	}'
fi
POLLS_ROUTE=
if [ "$POLLS" = true ]; then
    POLLS_ROUTE='
	# Anonymous polls: votes counted out of the rooms.
	handle /polls/* {
		reverse_proxy polls:8080
	}'
fi
WORKFLOWS_ROUTE=
if [ "$WORKFLOWS" = true ]; then
    WORKFLOWS_ROUTE='
	# Workflows: the keys admins give the bot for live alerts (only this;
	# the rest is the homeserver talking to it inside).
	handle /workflows/* {
		reverse_proxy workflows:8080
	}'
fi
HOOKSHOT_ROUTE=
if [ "$HOOKSHOT" = true ]; then
    HOOKSHOT_ROUTE='
	# Webhooks for hookshot, which takes them at /webhook.
	handle_path /hookshot/* {
		reverse_proxy hookshot:9000
	}'
fi
CALENDAR_ROUTE=
if [ "$CALENDAR" = true ]; then
    CALENDAR_ROUTE='
	# Calendar feeds: links for calendar apps to subscribe to.
	handle /calendar/* {
		reverse_proxy calendar:8080
	}'
fi
# Chat apps bridged in: each bridge's sign-in API (bridgev2's provisioning
# API), which takes the person's own access token and checks it with Synapse.
BRIDGES_ROUTE=
for b in $(printf '%s' "$BRIDGES" | tr ',' ' '); do
    BRIDGES_ROUTE="$BRIDGES_ROUTE
	handle_path /bridges/$b/* {
		rewrite * /_matrix/provision{uri}
		reverse_proxy $b:$(bridge_port "$b")
	}"
done
INVITES_ROUTE=
if [ "$INVITE_LINKS" = true ]; then
    INVITES_ROUTE='
	# Invite links: making them, and their pages.
	@invites path /invites/* /invite/*
	handle @invites {
		reverse_proxy invites:8080
	}'
fi
DISCORD_ROUTE=
if [ "$DISCORD" = true ]; then
    DISCORD_ROUTE='
	# The Discord bridge: Miscord'"'"'s guide to it, and our people'"'"'s pictures,
	# which Discord fetches for the messages it relays.
	handle /discord/* {
		reverse_proxy discordsetup:8080
	}
	handle /mautrix-discord/avatar/* {
		reverse_proxy discord:29334
	}'
fi
# Going live: Miscord finds the stream-key service here.
LIVE_WELL_KNOWN=
[ "$LIVE" = false ] || LIVE_WELL_KNOWN=$(printf ',"com.miscord.live":{"stream_key_url":"https://rtc.%s%s/live/stream_key"}' "$D" "$PORT")
# Call links: Miscord finds where they're made here.
CALLLINKS_WELL_KNOWN=
[ "$CALL_LINKS" = false ] || CALLLINKS_WELL_KNOWN=$(printf ',"com.miscord.call_links":{"url":"https://rtc.%s%s/calllinks"}' "$D" "$PORT")
# Anonymous polls: Miscord finds where votes are counted here.
POLLS_WELL_KNOWN=
[ "$POLLS" = false ] || POLLS_WELL_KNOWN=$(printf ',"com.miscord.polls":{"url":"https://matrix.%s%s/polls"}' "$D" "$PORT")
# Workflows: Miscord finds where admins give the bot keys here.
WORKFLOWS_WELL_KNOWN=
[ "$WORKFLOWS" = false ] || WORKFLOWS_WELL_KNOWN=$(printf ',"com.miscord.workflows":{"url":"https://matrix.%s%s/workflows"}' "$D" "$PORT")
# Calendar feeds: Miscord finds where they're made here.
CALENDAR_WELL_KNOWN=
[ "$CALENDAR" = false ] || CALENDAR_WELL_KNOWN=$(printf ',"com.miscord.calendar":{"url":"https://matrix.%s%s/calendar"}' "$D" "$PORT")
# Invite links: Miscord finds where they're made here.
INVITES_WELL_KNOWN=
[ "$INVITE_LINKS" = false ] || INVITES_WELL_KNOWN=$(printf ',"com.miscord.invites":{"url":"https://matrix.%s%s/invites"}' "$D" "$PORT")
# Bringing Discord servers over: Miscord finds the guide here.
DISCORD_WELL_KNOWN=
[ "$DISCORD" = false ] || DISCORD_WELL_KNOWN=$(printf ',"com.miscord.discord_bridge":{"url":"https://matrix.%s%s/discord"}' "$D" "$PORT")
# The server's limits that aren't in the spec: the sharpest stream.
LIMITS_WELL_KNOWN=
[ -z "$STREAM_MAX" ] || LIMITS_WELL_KNOWN=$(printf ',"com.miscord.limits":{"stream":{"height":%s,"fps":%s}}' "${STREAM_MAX%p*}" "${STREAM_MAX#*p}")
# Chat apps bridged in: Miscord signs each person in to theirs here.
BRIDGES_WELL_KNOWN=
if [ -n "$BRIDGES" ]; then
    BRIDGES_WELL_KNOWN=',"com.miscord.bridges":{'
    first=true
    for b in $(printf '%s' "$BRIDGES" | tr ',' ' '); do
        $first || BRIDGES_WELL_KNOWN="$BRIDGES_WELL_KNOWN,"
        first=false
        BRIDGES_WELL_KNOWN=$(printf '%s"%s":{"url":"https://matrix.%s%s/bridges/%s"}' "$BRIDGES_WELL_KNOWN" "$b" "$D" "$PORT" "$b")
    done
    BRIDGES_WELL_KNOWN="$BRIDGES_WELL_KNOWN}"
fi
# The bots this server offers, for Miscord's "Add to server" (./manage.sh
# offer, and hookshot when it's on).
BOTS_WELL_KNOWN=$(printf ',"com.miscord.bots":{"url":"https://%s%s/.well-known/miscord/bots.json"}' "$D" "$PORT")
./manage.sh offers
CLIENT_WELL_KNOWN=$(printf '{"m.homeserver":{"base_url":"%s"},"org.matrix.msc2965.authentication":{"issuer":"%s/","account":"%s/account/"},"org.matrix.msc4143.rtc_foci":[{"type":"livekit","livekit_service_url":"%s"}]%s%s%s%s%s}' \
    "$HOMESERVER" "$AUTH" "$AUTH" "$JWT" "$LIVE_WELL_KNOWN" "$POLLS_WELL_KNOWN" "$CALLLINKS_WELL_KNOWN" "$DISCORD_WELL_KNOWN" "$BOTS_WELL_KNOWN$CALENDAR_WELL_KNOWN$BRIDGES_WELL_KNOWN$WORKFLOWS_WELL_KNOWN$INVITES_WELL_KNOWN$LIMITS_WELL_KNOWN")
{
    echo "{"
    echo "	http_port $HTTP_PORT"
    echo "	https_port $HTTPS_PORT"
    [ -z "$ACME_EMAIL" ] || echo "	email $ACME_EMAIL"
    [ "$TLS" = acme ] || echo "	local_certs"
    # TURN over TLS: connections for turn.$D go to LiveKit's TURN server
    # (Caddy still answers the ACME checks for its certificate),
    # everything else to the sites below.
    if [ "$TURN" = true ]; then
        cat <<EOF
	servers {
		listener_wrappers {
			layer4 {
				@turn {
					tls sni turn.$D
					not tls alpn acme-tls/1
				}
				route @turn {
					tls
					proxy {
						proxy_protocol v2
						upstream livekit:5349
					}
				}
			}
			tls
		}
	}
EOF
    fi
    echo "}"
    # Servers look for .well-known on 443 whatever the port, so a box on
    # another port (for testing) answers there too, for the services inside.
    if [ -n "$PORT" ]; then SITE="$D, $D:443"; else SITE=$D; fi
    cat <<EOF

$SITE {
	handle /.well-known/matrix/* {
		header Content-Type application/json
		header Access-Control-Allow-Origin *
		respond /.well-known/matrix/server \`{"m.server":"matrix.$D:$HTTPS_PORT"}\`
		respond /.well-known/matrix/client \`$CLIENT_WELL_KNOWN\`
		respond 404
	}
	handle /.well-known/miscord/bots.json {
		header Access-Control-Allow-Origin *
		root * /srv
		rewrite * /bots.json
		file_server
	}
$SITE_ROOT
}

EOF
    # The site's own domain, when it has one, and the domains sent to it.
    if [ "$SIGNUP" = true ] && [ "$SITE_HOST" != "$D" ]; then
        cat <<EOF
$SITE_HOST {
	# The front page and signing up with an invite (signup/).
	reverse_proxy signup:8080
}

EOF
    fi
    for name in $(printf '%s' "$REDIRECT_DOMAINS" | tr ',' ' '); do
        cat <<EOF
$name {
	redir https://$SITE_HOST$PORT{uri}
}

EOF
    done
    cat <<EOF
matrix.$D {
	# MAS answers the older password login, so clients without OIDC work.
	@compat path_regexp ^/_matrix/client/[^/]+/(login|logout|refresh)
	handle @compat {
		reverse_proxy mas:8080
	}$MAUBOT_ROUTE
	handle /_matrix/* {
		reverse_proxy synapse:8008
	}
	handle /_synapse/client/* {
		reverse_proxy synapse:8008
	}$HOOKSHOT_ROUTE$POLLS_ROUTE$WORKFLOWS_ROUTE$CALENDAR_ROUTE$DISCORD_ROUTE$INVITES_ROUTE$BRIDGES_ROUTE
	handle {
		respond 404
	}
}

auth.$D {
	reverse_proxy mas:8080
}

rtc.$D {
	handle_path /livekit/jwt/* {
		reverse_proxy lk-jwt:8080
	}$LIVE_ROUTE$CALLLINKS_ROUTE
	handle_path /livekit/sfu/* {
		reverse_proxy livekit:7880
	}
	handle {
		respond 404
	}
}

push.$D {
	reverse_proxy ntfy:8080
}
EOF
    # TURN's certificate: Caddy gets it for this name and hands TURN's TLS
    # connections above to LiveKit before they'd reach this. From ZeroSSL,
    # not Let's Encrypt: WebRTC checks TURN's certificate against roots of
    # its own (on Linux and Android, where it has no OS store to ask), and
    # Let's Encrypt's aren't among them; ZeroSSL's (Sectigo's USERTrust) are.
    # GlitchTip: reports up to 40 MB, as its docs proxy them.
    if [ "$GLITCHTIP" = true ]; then
        cat <<EOF

problems.$D {
	request_body {
		max_size 40MB
	}
	reverse_proxy glitchtip:8000
}
EOF
    fi
    if [ "$TURN" = true ]; then
        TURN_TLS=
        [ "$TLS" = internal ] || TURN_TLS="
	tls {
		issuer acme {
			dir https://acme.zerossl.com/v2/DV90
			email $ACME_EMAIL
		}
	}"
        cat <<EOF

turn.$D {$TURN_TLS
	respond 404
}
EOF
    fi
} >data/caddy/Caddyfile

# hookshot: webhooks (at https://matrix.$D/hookshot/webhook/...) and feeds,
# for this server's users to set up in rooms where they may, encrypted rooms
# too (its keys in data/hookshot/cryptostore, its cache in Redis).
if [ "$HOOKSHOT" = true ]; then
    if [ ! -f data/hookshot/passkey.pem ]; then
        # Encrypts the tokens people log in to other services with.
        docker run --rm -q --entrypoint node "$HOOKSHOT_IMAGE" -e \
            "process.stdout.write(require('crypto').generateKeyPairSync('rsa',{modulusLength:4096}).privateKey.export({type:'pkcs8',format:'pem'}))" \
            >data/hookshot/passkey.pem
        grep -q 'PRIVATE KEY' data/hookshot/passkey.pem || { echo "couldn't make hookshot's key" >&2; rm data/hookshot/passkey.pem; exit 1; }
    fi
    cat >data/synapse/hookshot.yaml <<EOF
id: hookshot
as_token: "$HOOKSHOT_AS_TOKEN"
hs_token: "$HOOKSHOT_HS_TOKEN"
url: http://hookshot:9993
sender_localpart: hookshot
rate_limited: false
receive_ephemeral: true
de.sorunome.msc2409.push_ephemeral: true
# Encryption: device lists and key counts (MSC3202), its device made by
# Synapse without a login, which MAS doesn't offer (MSC4190).
org.matrix.msc3202: true
io.element.msc4190: true
namespaces:
  rooms: []
  aliases: []
  users:
    - {regex: '@_webhooks_.*:$(printf '%s' "$D" | sed 's/\./\\./g')', exclusive: true}
EOF
    cp data/synapse/hookshot.yaml data/hookshot/registration.yml
    cat >data/hookshot/config.yml <<EOF
bridge:
  domain: "$D"
  url: http://synapse:8008
  mediaUrl: "$HOMESERVER"
  port: 9993
  bindAddress: 0.0.0.0
passFile: /data/passkey.pem
cache:
  redisUri: redis://redis:6379
encryption:
  storagePath: /data/cryptostore
logging:
  level: info
  colorize: false
listeners:
  - port: 9000
    bindAddress: 0.0.0.0
    resources: [webhooks, widgets]
# Its widget API, which Miscord manages a channel's webhooks and feeds with
# (at $HOMESERVER/hookshot/widgetapi). People sign in to it with an OpenID
# token, checked with Synapse here directly rather than over the internet.
widgets:
  publicUrl: "$HOMESERVER/hookshot/widgetapi/v1/static/"
  openIdOverrides:
    "$D": "http://synapse:8008"
bot:
  displayname: Hookshot
permissions:
  # This server's users may add webhooks and feeds to rooms they moderate.
  - actor: "$D"
    services:
      - service: "*"
        level: manageConnections
generic:
  enabled: true
  outbound: false
  urlPrefix: "$HOMESERVER/hookshot/webhook/"
  userIdPrefix: _webhooks_
  allowJsTransformationFunctions: false
  waitForComplete: false
  enableHttpGet: false
  includeHookBody: true
  payloadSizeLimit: 1mb
feeds:
  enabled: true
  pollIntervalSeconds: 600
  pollTimeoutSeconds: 30
  pollConcurrency: 4
EOF
else
    rm -f data/synapse/hookshot.yaml
fi

# The Discord bridge (mautrix-discord) and Miscord's guide to it
# (discordsetup.py). Bot logins only: the guide turns a person's own token
# away, and the bridge's own commands are for this server's people alone.
# Its keys for encrypted rooms come from Synapse without a login (MSC4190),
# as hookshot's do.
if [ "$DISCORD" = true ]; then
    DOMAIN_RE=$(printf '%s' "$D" | sed 's/\./\\./g')
    cat >data/synapse/discord.yaml <<EOF
id: discord
as_token: "$DISCORD_AS_TOKEN"
hs_token: "$DISCORD_HS_TOKEN"
url: http://discord:29334
sender_localpart: discordbot
rate_limited: false
receive_ephemeral: true
de.sorunome.msc2409.push_ephemeral: true
org.matrix.msc3202: true
io.element.msc4190: true
namespaces:
  rooms: []
  aliases: []
  users:
    - {regex: '@discordbot:$DOMAIN_RE', exclusive: true}
    - {regex: '@discord_.*:$DOMAIN_RE', exclusive: true}
EOF
    cp data/synapse/discord.yaml data/discord/registration.yaml
    cat >data/discord/config.yaml <<EOF
homeserver:
    address: http://synapse:8008
    domain: "$D"
    software: standard
    status_endpoint: null
    message_send_checkpoint_endpoint: null
    async_media: false
    websocket: false
    ping_interval_seconds: 0
appservice:
    address: http://discord:29334
    hostname: 0.0.0.0
    port: 29334
    database:
        type: sqlite3-fk-wal
        uri: file:/data/mautrix-discord.db?_txlock=immediate
        max_open_conns: 5
        max_idle_conns: 1
        max_conn_idle_time: null
        max_conn_lifetime: null
    id: discord
    bot:
        username: discordbot
        displayname: Discord bridge
        avatar: ""
    ephemeral_events: true
    async_transactions: false
    as_token: "$DISCORD_AS_TOKEN"
    hs_token: "$DISCORD_HS_TOKEN"
bridge:
    username_template: discord_{{.}}
    displayname_template: '{{if .Webhook}}Webhook{{else}}{{or .GlobalName .Username}}{{if .Bot}} (bot){{end}}{{end}}'
    # Miscord puts the # before a channel's name itself.
    channel_name_template: '{{.Name}}'
    guild_name_template: '{{.Name}}'
    private_chat_portal_meta: default
    # Discord fetches our people's pictures from here, for the messages it
    # relays with their names.
    public_address: "$HOMESERVER"
    avatar_proxy_key: "$DISCORD_AVATAR_KEY"
    portal_message_buffer: 128
    startup_private_channel_create_limit: 5
    delivery_receipts: false
    message_status_events: false
    message_error_notices: true
    # Anyone in the server may join its channels, as on Discord.
    restricted_rooms: true
    autojoin_thread_on_open: true
    embed_fields_as_tables: true
    mute_channels_on_create: false
    sync_direct_chat_list: false
    resend_bridge_info: false
    custom_emoji_reactions: true
    delete_portal_on_channel_delete: false
    # The server stays ours if the bot leaves (or is kicked from) Discord's.
    delete_guild_on_leave: false
    federate_rooms: true
    prefix_webhook_messages: true
    enable_webhook_avatars: true
    use_discord_cdn_upload: true
    forbid_dming_strangers: true
    proxy:
    cache_media: unencrypted
    direct_media:
        enabled: false
        server_name: ""
        well_known_response:
        allow_proxy: true
        server_key: generate
    animated_sticker:
        target: webp
        args: {width: 320, height: 320, fps: 25}
    double_puppet_server_map: {}
    double_puppet_allow_discovery: false
    login_shared_secret_map: {}
    command_prefix: '!discord'
    management_room_text:
        welcome: "Hello, I'm the Discord bridge."
        welcome_connected: "Use \`help\` for help."
        welcome_unconnected: "Bring a Discord server over from Miscord: + → Bring over a Discord server."
        additional_help: ""
    # A server arrives with its recent history, and catches up on what it
    # missed while the bridge was down.
    backfill:
        forward_limits:
            initial: {dm: 0, channel: 50, thread: 20}
            missed: {dm: 0, channel: 1000, thread: 200}
        max_guild_members: -1
    encryption:
        allow: true
        default: false
        appservice: true
        msc4190: true
        require: false
        allow_key_sharing: false
        plaintext_mentions: true
        delete_keys:
            delete_outbound_on_ack: false
            dont_store_outbound: false
            ratchet_on_decrypt: false
            delete_fully_used_on_decrypt: false
            delete_prev_on_new_session: false
            delete_on_device_delete: false
            periodically_delete_expired: false
            delete_outdated_inbound: false
        verification_levels:
            receive: unverified
            send: unverified
            share: cross-signed-tofu
        rotation:
            enable_custom: false
            milliseconds: 604800000
            messages: 100
            disable_device_change_key_rotation: false
    # For discordsetup only, on the box's network.
    provisioning:
        prefix: /_matrix/provision
        shared_secret: "$DISCORD_PROVISIONING_SECRET"
        debug_endpoints: false
    # Everyone else's messages go to Discord through a channel's relay
    # webhook, with their names and pictures.
    permissions:
        "*": relay
        "$D": user
logging:
    min_level: info
    writers:
    - type: stdout
      format: pretty
EOF
    cat >data/discordsetup/discordsetup.env <<EOF
MISCORD_DOMAIN=$D
DISCORD_AS_TOKEN=$DISCORD_AS_TOKEN
DISCORD_PROVISIONING_SECRET=$DISCORD_PROVISIONING_SECRET
DISCORDSETUP_PUBLIC_URL=$HOMESERVER/discord
REGISTRATION=$REGISTRATION
MAS_CLIENT_ID=$DISCORDSETUP_MAS_CLIENT
MAS_CLIENT_SECRET=$DISCORDSETUP_MAS_SECRET
EOF
    docker compose build -q discordsetup >/dev/null 2>&1 || { echo "couldn't build the Discord bridge's guide: docker compose build discordsetup" >&2; exit 1; }
else
    rm -f data/synapse/discord.yaml
fi

# Chat apps bridged in (mautrix's bridgev2 bridges): each person signs in to
# their own WhatsApp, Signal, Telegram, Slack or texts (Google Messages,
# paired with their Android phone) from Miscord (Settings →
# Other chat apps), through the bridge's sign-in API, and their chats come
# in as DMs and groups. A config of what Miscord needs; the bridge fills in
# the rest from its own example as it starts. Double puppeting (our own
# messages sent from the phone show as ours) through an application service
# of its own that may act as anyone here.
DOMAIN_RE=$(printf '%s' "$D" | sed 's/\./\\./g')
for b in whatsapp signal telegram slack gmessages; do
    if ! has_bridge "$b"; then
        rm -f "data/synapse/$b.yaml"
        continue
    fi
    B=$(printf '%s' "$b" | tr 'a-z' 'A-Z')
    eval "AS=\$${B}_AS_TOKEN HS=\$${B}_HS_TOKEN PROV=\$${B}_PROVISIONING_SECRET PICKLE=\$${B}_PICKLE_KEY"
    BPORT=$(bridge_port "$b")
    cat >"data/synapse/$b.yaml" <<EOF
id: $b
as_token: "$AS"
hs_token: "$HS"
url: http://$b:$BPORT
sender_localpart: ${b}bot
rate_limited: false
receive_ephemeral: true
de.sorunome.msc2409.push_ephemeral: true
org.matrix.msc3202: true
io.element.msc4190: true
namespaces:
  rooms: []
  aliases: []
  users:
    - {regex: '@${b}bot:$DOMAIN_RE', exclusive: true}
    - {regex: '@${b}_.*:$DOMAIN_RE', exclusive: true}
EOF
    cp "data/synapse/$b.yaml" "data/$b/registration.yaml"
    NETWORK=
    # Texts are a place of their own: the bridge's space for them, which
    # Miscord shows as a server on the list. Other apps' chats are among
    # the DMs and groups.
    SPACES=false
    [ "$b" != gmessages ] || SPACES=true
    if [ "$b" = telegram ]; then
        NETWORK="network:
    api_id: $TELEGRAM_API_ID
    api_hash: \"$TELEGRAM_API_HASH\""
    fi
    # Channels by their names alone: Miscord puts the # in front itself
    # (the bridge's own names start public channels with one).
    if [ "$b" = slack ]; then
        NETWORK="network:
    channel_name_template: '{{.Name}}{{if .IsNoteToSelf}} (you){{end}}'"
    fi
    cat >"data/$b/config.yaml" <<EOF
homeserver:
    address: http://synapse:8008
    domain: "$D"
    software: standard
appservice:
    address: http://$b:$BPORT
    hostname: 0.0.0.0
    port: $BPORT
    id: $b
    bot:
        username: ${b}bot
        displayname: $(bridge_name "$b") bridge
    ephemeral_events: true
    as_token: "$AS"
    hs_token: "$HS"
    username_template: ${b}_{{.}}
database:
    type: sqlite3-fk-wal
    uri: file:/data/mautrix-$b.db?_txlock=immediate
bridge:
    # Chats come in as Miscord shows them: no space of their own per
    # account, but for texts.
    personal_filtering_spaces: $SPACES
    # Signed in from Miscord; the bridge's own commands are for this
    # server's people alone.
    permissions:
        "*": relay
        "$D": user
    # Signing out takes its chats (and a Slack workspace's server) away
    # with it: rooms only we were in are deleted, and we leave the rest.
    # A sign-in that stopped working keeps them, to come back to.
    cleanup_on_logout:
        enabled: true
        manual:
            private: delete
            relayed: kick
            shared_no_users: delete
            shared_has_users: kick
        bad_credentials:
            private: nothing
            relayed: nothing
            shared_no_users: nothing
            shared_has_users: nothing
matrix:
    message_status_events: false
    delivery_receipts: false
    sync_direct_chat_list: true
# Miscord signs people in here, with their own access tokens.
provisioning:
    shared_secret: "$PROV"
    allow_matrix_auth: true
backfill:
    enabled: true
    max_initial_messages: 50
    max_catchup_messages: 500
double_puppet:
    secrets:
        "$D": "as_token:$DOUBLEPUPPET_AS_TOKEN"
# Keys for encrypted rooms from Synapse without a login (MSC4190), as the
# Discord bridge's.
encryption:
    allow: true
    default: true
    appservice: true
    msc4190: true
    # Cross-signs its own device, as clients now send keys only to devices
    # their owners verified (Element's default since April 2026).
    self_sign: true
    require: false
    allow_key_sharing: true
    pickle_key: "$PICKLE"
$NETWORK
logging:
    min_level: info
    writers:
    - type: stdout
      format: pretty
EOF
done
if [ -n "$BRIDGES" ]; then
    cat >data/synapse/doublepuppet.yaml <<EOF
# Lets the bridges send what we send from our phones as us.
id: doublepuppet
url:
as_token: "$DOUBLEPUPPET_AS_TOKEN"
hs_token: "$(printf 'hs-%s' "$DOUBLEPUPPET_AS_TOKEN" | sha256sum | cut -c1-64)"
sender_localpart: doublepuppet
rate_limited: false
namespaces:
  users:
    - {regex: '@.*:$DOMAIN_RE', exclusive: false}
EOF
else
    rm -f data/synapse/doublepuppet.yaml
fi

# Draupnir: its config, and the first time, its account and access token.
# Making the account takes MAS and Synapse running, so they're started here.
if [ -n "$DRAUPNIR_MANAGER" ]; then
    cat >data/draupnir/config/production.yaml <<EOF
homeserverUrl: "http://synapse:8008"
rawHomeserverUrl: "http://synapse:8008"
dataPath: /data/storage
initialManager: "$DRAUPNIR_MANAGER"
# Only the management room's members can invite it to rooms.
autojoinOnlyIfManager: true
recordIgnoredInvites: false
# The rooms it looks after are the ones it's asked to protect.
protectAllJoinedRooms: false
# Synapse's module asks it about invites, on the box's network only.
web:
  enabled: true
  address: 0.0.0.0
  port: 8080
  synapseHTTPAntispam:
    enabled: true
    authorization: "$DRAUPNIR_ANTISPAM_TOKEN"
EOF
    if [ ! -s data/draupnir/access-token ]; then
        echo "Making Draupnir's account..."
        docker compose up -d synapse mas >/dev/null 2>&1
        ./manage.sh bot draupnir Draupnir | sed -n 's/^access_token: //p' >data/draupnir/access-token
        [ -s data/draupnir/access-token ] || { echo "couldn't make a token for Draupnir" >&2; exit 1; }
        # A new Draupnir answers every command twice until it's restarted
        # (its issue #502): started here, and restarted once it's up.
        echo "Starting Draupnir the first time..."
        docker compose up -d draupnir >/dev/null 2>&1
        tries=0
        until docker compose logs draupnir 2>&1 | grep -q 'Startup complete'; do
            tries=$((tries + 1))
            [ $tries -lt 90 ] || { echo "Draupnir didn't start: docker compose logs draupnir" >&2; exit 1; }
            sleep 2
        done
        docker compose restart draupnir >/dev/null 2>&1
        echo "Draupnir has invited $DRAUPNIR_MANAGER to its management room."
    fi
fi

# maubot: its config, with a database of its own (SQLite) and the bots' crypto
# keys in it, so bots made with a device ID work in encrypted rooms.
if [ "$MAUBOT" = true ]; then
    cat >data/maubot/config.yaml <<EOF
database: sqlite:/data/maubot.db
crypto_database: default
crypto_db_pickle_key: "$MAUBOT_PICKLE_KEY"
plugin_directories:
  upload: /data/plugins
  load: [/data/plugins]
  trash: /data/trash
plugin_databases:
  sqlite: /data/dbs
  postgres: null
server:
  hostname: 0.0.0.0
  port: 29316
  public_url: "$HOMESERVER"
  ui_base_path: /_matrix/maubot
  plugin_base_path: /_matrix/maubot/plugin/
  override_resource_path: /opt/maubot/frontend
  unshared_secret: "$MAUBOT_SECRET"
homeservers:
  $D:
    url: http://synapse:8008
    secret: null
# The password is hashed when maubot starts.
admins:
  root: ""
  admin: "$MAUBOT_PASSWORD"
api_features:
  login: true
  plugin: true
  plugin_upload: true
  instance: true
  instance_database: true
  client: true
  client_proxy: true
  client_auth: true
  dev_open: false
  log: true
logging:
  version: 1
  formatters:
    normal:
      format: "[%(levelname)s@%(name)s] %(message)s"
  handlers:
    console:
      class: logging.StreamHandler
      formatter: normal
  loggers:
    maubot: {level: INFO}
    mau: {level: INFO}
    aiohttp: {level: WARNING}
  root:
    level: INFO
    handlers: [console]
EOF
fi

# The key signer (keysigner/keysigner.py): cross-signs hookshot and its webhooks' users, the Discord
# bridge and maubot's bots, which can't themselves (the bridgev2 bridges
# do, with self_sign). Their cross-signing keys stay in data/keysigner.
if [ "$HOOKSHOT" = true ] || [ "$DISCORD" = true ] || [ "$MAUBOT" = true ]; then
    SIGNED=
    # Hookshot's webhooks post as their own users (@_webhooks_…), each with
    # a device of its own: those are signed too.
    [ "$HOOKSHOT" = false ] || SIGNED="@hookshot:$D $HOOKSHOT_AS_TOKEN _webhooks_"
    [ "$DISCORD" = false ] || SIGNED="${SIGNED:+$SIGNED,}@discordbot:$D $DISCORD_AS_TOKEN"
    MAUBOT_DB=
    [ "$MAUBOT" = false ] || MAUBOT_DB=/maubot/maubot.db
    cat >data/keysigner/keysigner.env <<EOF
KEYSIGNER_AS_BOTS=$SIGNED
MAUBOT_DB=$MAUBOT_DB
EOF
    chmod 600 data/keysigner/keysigner.env
    docker compose build -q keysigner >/dev/null 2>&1 || { echo "couldn't build the key signer: docker compose build keysigner" >&2; exit 1; }
fi

# Calendar feeds (calendar/): a server's events as a link calendar apps
# subscribe to, read through Synapse's admin API with a token MAS issues.
if [ "$CALENDAR" = true ]; then
    cat >data/calendar/calendar.env <<EOF
MISCORD_DOMAIN=$D
CALENDAR_PUBLIC_URL=$HOMESERVER/calendar
MAS_CLIENT_ID=$CALENDAR_MAS_CLIENT
MAS_CLIENT_SECRET=$CALENDAR_MAS_SECRET
EOF
    docker compose build -q calendar >/dev/null 2>&1 || { echo "couldn't build the calendar feeds: docker compose build calendar" >&2; exit 1; }
fi

# The front page and sign-up (signup/): accounts made with invite codes,
# through MAS's admin API.
if [ "$SIGNUP" = true ]; then
    cat >data/signup/signup.env <<EOF
APP_NAME=Miscord
APP_ENV=production
APP_DEBUG=false
APP_KEY=$SIGNUP_APP_KEY
APP_URL=https://$SITE_HOST$PORT
LOG_CHANNEL=stderr
LOG_LEVEL=info
SESSION_DRIVER=file
SESSION_SECURE_COOKIE=true
CACHE_STORE=file
MISCORD_DOMAIN=$D
MISCORD_DISCORD=$DISCORD
MAS_URL=http://mas:8080
MAS_ADMIN_URL=http://mas:8081
MAS_CLIENT_ID=$SIGNUP_MAS_CLIENT
MAS_CLIENT_SECRET=$SIGNUP_MAS_SECRET
ALTCHA_KEY=$SIGNUP_ALTCHA_KEY
SIGNUP_RULES_URL=$SIGNUP_RULES_URL
INVITES_URL=$([ "$INVITE_LINKS" = false ] || echo http://invites:8080)
EOF
    docker compose build -q signup >/dev/null 2>&1 || { echo "couldn't build the sign-up page: docker compose build signup" >&2; exit 1; }
fi

# GlitchTip: problem reports from Miscord. No open sign-up; mail as MAS's.
if [ "$GLITCHTIP" = true ]; then
    urlencode() {
        rest=$1
        while [ -n "$rest" ]; do
            tail=${rest#?}
            c=${rest%"$tail"}
            rest=$tail
            case $c in
                [A-Za-z0-9._~-]) printf '%s' "$c" ;;
                *) printf '%%%02X' "'$c" ;;
            esac
        done
    }
    if [ -n "$SMTP_HOST" ]; then
        case "$SMTP_MODE" in tls) scheme=smtp+ssl ;; starttls) scheme=smtp+tls ;; *) scheme=smtp ;; esac
        login=
        [ -z "$SMTP_USER" ] || login="$(urlencode "$SMTP_USER"):$(urlencode "$SMTP_PASSWORD")@"
        EMAIL_URL="$scheme://$login$SMTP_HOST:$SMTP_PORT"
    else
        EMAIL_URL=consolemail://
    fi
    cat >data/glitchtip/glitchtip.env <<EOF
DATABASE_URL=postgres://glitchtip:$GLITCHTIP_DB_PASSWORD@postgres:5432/glitchtip
VALKEY_URL=
SECRET_KEY=$GLITCHTIP_SECRET_KEY
GLITCHTIP_DOMAIN=https://problems.$D$PORT
DEFAULT_FROM_EMAIL=$FROM
EMAIL_URL=$EMAIL_URL
SERVER_ROLE=all_in_one
ENABLE_USER_REGISTRATION=False
ENABLE_ORGANIZATION_CREATION=False
GLITCHTIP_RETENTION_DAYS=$GLITCHTIP_KEEP_DAYS
EOF
fi

# Bots turned off: compose leaves a service whose profile is off running, so
# they're stopped here (their data stays, for turning them on again).
for svc in draupnir hookshot redis maubot ingress live polls automod workflows calllinks invites discord discordsetup signup calendar glitchtip glitchtip-db; do
    case $svc in
        redis) wanted="hookshot live" ;;
        ingress) wanted=live ;;
        discord | discordsetup) wanted=discord ;;
        glitchtip-db) wanted=glitchtip ;;
        *) wanted=$svc ;;
    esac
    keep=false
    for p in $wanted; do
        case ",$PROFILES," in *",$p,"*) keep=true ;; esac
    done
    [ $keep = false ] || continue
    [ -z "$(docker compose ps -q "$svc" 2>/dev/null)" ] || docker compose rm -sf "$svc" >/dev/null 2>&1
done

# The services read their config when they start, and compose restarts them
# only for changes of its own (images, ports), not for these files.
if [ -n "$(docker compose ps -q 2>/dev/null)" ]; then
    echo "Configuration written to data/. Next, to apply it: docker compose up -d --force-recreate"
else
    echo "Configuration written to data/. Next: docker compose up -d"
fi
