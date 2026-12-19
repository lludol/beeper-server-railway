#!/bin/sh
# shellcheck shell=sh
# beeper-login you@example.com
# Signs this Beeper Server in to your Beeper account. Run it in the service's
# shell (`railway ssh`): Beeper emails you a code, then asks you to confirm the
# new device from another signed-in Beeper app (emoji check).
set -eu

if [ "$(id -u)" = 0 ]; then
    exec setpriv --reuid 10001 --regid 10001 --init-groups env HOME=/data XDG_CACHE_HOME=/data/cache "$0" "$@"
fi
if [ $# -ne 1 ]; then
    echo "usage: beeper-login you@example.com" >&2
    exit 2
fi

# The CLI unpacks itself on its first run and prints archive warnings: do it quietly first.
beeper --version >/dev/null 2>&1 || true

beeper setup --remote "http://127.0.0.1:${PORT:-23373}" --email "$1"
beeper status || true
echo
echo "Done. Give your clients the token printed by: beeper-token"
