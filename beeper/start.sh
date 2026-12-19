#!/bin/sh
# shellcheck shell=sh
# Container CMD. Starts as root only to give the /data volume to the beeper
# user (uid 10001), then runs Beeper Server as that user on [::]:$PORT so other
# services of the Railway project reach it (IPv4 and IPv6 private network).
set -eu

if [ "$(id -u)" = 0 ]; then
    if [ "$(stat -c %u /data)" != 10001 ]; then
        echo "[beeper] giving /data to 10001:10001" >&2
        chown -R 10001:10001 /data
    fi
    exec setpriv --reuid 10001 --regid 10001 --init-groups "$0" "$@"
fi

PORT="${PORT:-23373}"
mkdir -p /data/server /data/cache

beeper-server --host=:: --port="$PORT" --data-dir=/data/server &
pid=$!

# Tell the user what to do next, once the API answers. /v1/app/setup answers
# without a token only while the server is not signed in yet.
(
    i=0
    while [ $i -lt 120 ]; do
        if curl -fsS -o /dev/null "http://127.0.0.1:${PORT}/v1/info" 2>/dev/null; then
            state="$(curl -sS "http://127.0.0.1:${PORT}/v1/app/setup" 2>/dev/null | sed -n 's/.*"state":"\([a-z-]*\)".*/\1/p')"
            if [ -n "$state" ] && [ "$state" != ready ]; then
                echo "[beeper] ======================================================================" >&2
                echo "[beeper] ACTION NEEDED: sign this Beeper Server in to your Beeper account." >&2
                echo "[beeper]   railway ssh --service <this service>" >&2
                echo "[beeper]   beeper-login you@example.com" >&2
                echo "[beeper] (state: ${state})" >&2
                echo "[beeper] ======================================================================" >&2
            else
                echo "[beeper] Beeper Server is ready on port ${PORT} (private network). Token for your clients: beeper-token" >&2
            fi
            exit 0
        fi
        i=$((i + 1))
        sleep 2
    done
    echo "[beeper] WARNING: the API did not answer on port ${PORT} within 4 minutes." >&2
) &

wait "$pid" && code=0 || code=$?
echo "[beeper] Beeper Server exited (code ${code}); Railway restarts the service." >&2
# Never exit 0: the ON_FAILURE restart policy must bring it back.
[ "$code" -eq 0 ] && code=1
exit "$code"
