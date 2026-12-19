#!/bin/sh
# shellcheck shell=sh
# beeper-cli <args>
# The Beeper CLI, run as the server's user (so /data keeps one owner), e.g.
#   beeper-cli status      beeper-cli accounts      beeper-cli verify
set -eu
if [ "$(id -u)" = 0 ]; then
    exec setpriv --reuid 10001 --regid 10001 --init-groups env HOME=/data XDG_CACHE_HOME=/data/cache "$0" "$@"
fi
exec beeper "$@"
