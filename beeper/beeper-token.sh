#!/bin/sh
# shellcheck shell=sh
# beeper-token
# Prints the access token your clients on the private network send as
# `Authorization: Bearer <token>`. It can read AND send in all your chats:
# paste it only into tools you trust, never into chat or git.
set -eu
f=/data/.beeper/config.json
if [ ! -s "$f" ]; then
    echo "Not signed in yet: run beeper-login you@example.com" >&2
    exit 1
fi
tok="$(sed -n 's/.*"accessToken": *"\([^"]*\)".*/\1/p' "$f" | head -n1)"
if [ -z "$tok" ]; then
    echo "No token found in $f: run beeper-login you@example.com" >&2
    exit 1
fi
printf '%s\n' "$tok"
