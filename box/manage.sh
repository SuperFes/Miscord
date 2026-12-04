#!/bin/sh
# MAS's admin commands, inside the running box. For example:
#
#   ./manage.sh register-user alice --admin     # asks for a password
#   ./manage.sh issue-user-registration-token   # a one-use invite to register
#   ./manage.sh issue-user-registration-token --usage-limit 20 --expires-in 604800
#   ./manage.sh set-password alice
#   ./manage.sh lock-user spammer
#
# ./manage.sh --help lists them all.
set -eu
cd "$(dirname "$0")"
exec docker compose exec mas mas-cli manage "$@"
