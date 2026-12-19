#!/usr/bin/env bash
#
# Local smoke test for beeper-server-railway.
#
#   scripts/test-local.sh
#
# 1. Builds the beeper image (beeper/Dockerfile). The build itself fails if a
#    download doesn't match its pinned checksum.
# 2. Boots it with a throwaway volume on an isolated Docker network, the way
#    Railway runs it (PORT set, no public port).
# 3. From a second container on that network (like another Railway service on
#    the private network), checks: /v1/info answers 200 and reports the server
#    listening on "::"; data routes need a token (401); the unsigned server says
#    needs-login; the logs print the ACTION NEEDED box; nothing runs as root;
#    /data belongs to uid 10001; the helpers are installed and behave
#    (beeper-token fails before sign-in, beeper-login prints its usage).
# 4. Restarts the container and checks the volume and the API survive.
#
# The real sign-in (email code + device verification) needs a Beeper account and
# another device: it is not part of this test.
#
# Exits non-zero on the first failed check. Containers, network and volume are
# removed on exit unless KEEP=1.
#
# Environment:
#   BOOT_TIMEOUT  seconds to wait for /v1/info (default 240)
#   KEEP=1        keep containers/volume for inspection
# pass() always returns 0, so `cond && pass .. || fail ..` is a safe if/else.
# shellcheck disable=SC2015
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
BOOT_TIMEOUT="${BOOT_TIMEOUT:-240}"
RUN_ID="$(head -c4 /dev/urandom | od -An -tx1 | tr -d ' \n')"
NAME="beeper-test-${RUN_ID}"
NET="beeper-test-net-${RUN_ID}"
VOL="beeper-test-data-${RUN_ID}"
IMAGE="beeper-railway:test"
CURL_IMAGE="curlimages/curl:8.11.1"
PORT=23373

PASS=0
pass() { PASS=$((PASS + 1)); echo "  ok   $*"; return 0; }
fail() { echo "  FAIL $*" >&2; echo "--- logs ($NAME) ---" >&2; docker logs "$NAME" 2>&1 | tail -n 60 >&2 || true; exit 1; }

cleanup() {
    if [ "${KEEP:-0}" = 1 ]; then
        echo "KEEP=1: container $NAME, network $NET and volume $VOL left in place"
        return
    fi
    docker rm -f "$NAME" >/dev/null 2>&1 || true
    docker network rm "$NET" >/dev/null 2>&1 || true
    docker volume rm "$VOL" >/dev/null 2>&1 || true
}
trap cleanup EXIT

# curl from another container on the same network (the "other Railway service").
peer() { docker run --rm --network "$NET" "$CURL_IMAGE" -sS -m 10 "$@"; }

wait_ready() {
    local deadline=$((SECONDS + BOOT_TIMEOUT))
    until [ "$(peer -o /dev/null -w '%{http_code}' "http://${NAME}:${PORT}/v1/info" 2>/dev/null || true)" = 200 ]; do
        [ $SECONDS -lt $deadline ] || fail "/v1/info did not answer within ${BOOT_TIMEOUT}s"
        docker inspect -f '{{.State.Running}}' "$NAME" 2>/dev/null | grep -q true || fail "container stopped"
        sleep 3
    done
}

echo "== build"
docker build -q -t "$IMAGE" "$ROOT/beeper" >/dev/null
pass "image builds (downloads match their checksums)"

echo "== boot"
docker network create "$NET" >/dev/null
docker volume create "$VOL" >/dev/null
docker run -d --name "$NAME" --network "$NET" -e PORT="$PORT" -v "$VOL:/data" "$IMAGE" >/dev/null
wait_ready
pass "/v1/info answers 200 from another container on the private network"

info="$(peer "http://${NAME}:${PORT}/v1/info")"
grep -q '"hostname":"::"' <<<"$info" && pass "listens on :: (IPv4 + IPv6)" || fail "not listening on :: ($info)"

code="$(peer -o /dev/null -w '%{http_code}' "http://${NAME}:${PORT}/v1/chats")"
[ "$code" = 401 ] && pass "data routes need a token (/v1/chats -> 401)" || fail "/v1/chats returned $code without a token"

code="$(peer -o /dev/null -w '%{http_code}' -X POST -H 'Content-Type: application/json' -d '{}' "http://${NAME}:${PORT}/v0/mcp")"
[ "$code" = 401 ] && pass "MCP needs a token (/v0/mcp -> 401)" || fail "/v0/mcp returned $code without a token"

setup="$(peer "http://${NAME}:${PORT}/v1/app/setup")"
grep -q '"state":"needs-login"' <<<"$setup" && pass "a new server waits for sign-in (needs-login)" || fail "unexpected setup state: $setup"

deadline=$((SECONDS + 60))
until docker logs "$NAME" 2>&1 | grep -q 'ACTION NEEDED'; do
    [ $SECONDS -lt $deadline ] || fail "no ACTION NEEDED box in the logs"
    sleep 2
done
docker logs "$NAME" 2>&1 | grep -q 'beeper-login you@example.com' && pass "logs tell the user to run beeper-login" || fail "logs miss the beeper-login hint"

root_procs="$(docker top "$NAME" -eo pid,uid,comm | awk 'NR>1 && $2==0 && $3!="tini" {print $3}')"
[ -z "$root_procs" ] && pass "nothing but tini runs as root" || fail "processes running as root: $root_procs"

owner="$(docker exec "$NAME" stat -c %u /data)"
[ "$owner" = 10001 ] && pass "/data belongs to uid 10001" || fail "/data owner is $owner"

for helper in beeper-login beeper-token beeper-cli beeper beeper-server; do
    docker exec "$NAME" sh -c "command -v $helper" >/dev/null || fail "$helper is not installed"
done
pass "helpers installed (beeper-login, beeper-token, beeper-cli)"

if docker exec "$NAME" beeper-token >/dev/null 2>&1; then fail "beeper-token printed something before sign-in"; fi
tok_msg="$(docker exec "$NAME" beeper-token 2>&1 || true)"
grep -q 'beeper-login' <<<"$tok_msg" && pass "beeper-token points to beeper-login before sign-in" || fail "beeper-token message: $tok_msg"

set +e
usage="$(docker exec "$NAME" beeper-login 2>&1)"; rc=$?
set -e
[ "$rc" = 2 ] && grep -q 'usage: beeper-login' <<<"$usage" && pass "beeper-login without an email prints its usage" || fail "beeper-login usage (rc $rc): $usage"

docker exec "$NAME" beeper-cli --version >/dev/null 2>&1 && pass "beeper-cli runs the Beeper CLI as uid 10001" || fail "beeper-cli --version"

echo "== restart"
docker exec -u 10001 "$NAME" sh -c 'echo kept > /data/.test-marker' || fail "cannot write to /data as uid 10001"
docker restart "$NAME" >/dev/null
wait_ready
[ "$(docker exec "$NAME" cat /data/.test-marker 2>/dev/null)" = kept ] && pass "volume survives a restart" || fail "volume content gone after restart"
docker exec "$NAME" test -d /data/server && pass "server data dir on the volume" || fail "/data/server missing"

echo
echo "All $PASS checks passed."
