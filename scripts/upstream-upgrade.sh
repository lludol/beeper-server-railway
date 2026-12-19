#!/usr/bin/env bash
#
# Upgrade the pinned Beeper downloads to their latest stable release.
#
#   scripts/upstream-upgrade.sh [server] [cli]      # default: both
#
# For each component:
#   1. Latest stable version and its checksum, from the publisher:
#        server: Beeper's update feed (stable channel, linux x64): version + sha512
#        cli:    the GitHub release marked "Latest" in beeper/cli: tag + the
#                sha256 digest GitHub records for the linux-x64 asset
#   2. If newer than the Dockerfile pin: branch upgrade/<component> from
#      origin/main, bump the version and checksum ARGs, add a CHANGELOG line,
#      push, open or update the PR. Patch and minor upgrades get auto-merge
#      (merged once CI passes); major upgrades get the `major-upgrade` label and
#      wait for a human.
#
# Environment:
#   GH_TOKEN   token allowed to push branches and open/merge PRs (required unless DRY_RUN=1)
#   DRY_RUN=1  only report what would change
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"

DOCKERFILE="beeper/Dockerfile"
FEED="https://api.beeper.com/desktop/update-feed.json?bundleID=com.automattic.beeper.server&platform=linux&channel=stable&arch=x64"

log() { echo "[upgrade] $*" >&2; }
die() { log "ERROR: $*"; exit 1; }

dockerfile_arg() { sed -n "s/^ARG $1=//p" "$DOCKERFILE" | head -n1; }

# 0 if $1 > $2 (versions like 1.2.3)
version_gt() { [ "$1" != "$2" ] && [ "$(printf '%s\n%s\n' "$1" "$2" | sort -V | tail -n1)" = "$1" ]; }
major_of() { echo "${1%%.*}"; }

# Prints "version|checksum|notes-url" for a component, or nothing if unavailable.
latest_of() {
    case "$1" in
        server)
            local json version sha
            json="$(curl -fsS "$FEED")" || return 0
            version="$(jq -r '.version // empty' <<<"$json")"
            sha="$(jq -r '.sha512 // empty' <<<"$json")"
            [[ "$version" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] || { log "server: feed version '$version' is not X.Y.Z"; return 0; }
            [[ "$sha" =~ ^[A-Za-z0-9+/]{86}==$ ]] || { log "server: feed sha512 missing or malformed"; return 0; }
            # The feed's URL must be the one the Dockerfile builds.
            [ "$(jq -r '.url' <<<"$json")" = "https://beeper-desktop.download.beeper.com/builds/beeper-server-${version}-linux-x64.tar.gz" ] \
                || { log "server: feed URL changed shape; update the Dockerfile by hand"; return 0; }
            echo "${version}|${sha}|${FEED}"
            ;;
        cli)
            local tag version digest
            tag="$(gh api repos/beeper/cli/releases/latest --jq .tag_name)"
            [[ "$tag" =~ ^v[0-9]+\.[0-9]+\.[0-9]+$ ]] || { log "cli: latest release '$tag' is not vX.Y.Z"; return 0; }
            version="${tag#v}"
            digest="$(gh api repos/beeper/cli/releases/latest \
                --jq ".assets[] | select(.name == \"beeper-cli-${version}-linux-x64.tar.gz\") | .digest")"
            [[ "$digest" =~ ^sha256:[0-9a-f]{64}$ ]] || { log "cli: $tag has no linux-x64 asset digest yet; retry next run"; return 0; }
            echo "${version}|${digest#sha256:}|https://github.com/beeper/cli/releases/tag/${tag}"
            ;;
        *) die "unknown component '$1' (expected: server, cli)" ;;
    esac
}

upgrade() {
    local component="$1" varg sarg name
    case "$component" in
        server) varg=BEEPER_VERSION; sarg=BEEPER_SHA512; name="Beeper Server" ;;
        cli)    varg=BEEPER_CLI_VERSION; sarg=BEEPER_CLI_SHA256; name="Beeper CLI" ;;
        *) die "unknown component '$component' (expected: server, cli)" ;;
    esac

    local current latest sum notes info
    current="$(dockerfile_arg "$varg")"
    info="$(latest_of "$component")"
    [ -n "$info" ] || return 0
    IFS='|' read -r latest sum notes <<<"$info"

    if ! version_gt "$latest" "$current"; then
        log "$name: up to date ($current)"
        return 0
    fi

    local kind="minor/patch"
    [ "$(major_of "$latest")" != "$(major_of "$current")" ] && kind="major"
    log "$name: $current -> $latest ($kind)"
    if [ "${DRY_RUN:-0}" = 1 ]; then
        return 0
    fi

    local branch="upgrade/${component}" title="Upgrade ${name} to ${latest}"

    # An open PR already targeting this exact version and still mergeable: nothing to do.
    local pr_number pr_title pr_mergeable
    pr_number="$(gh pr list --head "$branch" --state open --json number --jq '.[0].number // empty')"
    if [ -n "$pr_number" ]; then
        pr_title="$(gh pr view "$pr_number" --json title --jq .title)"
        pr_mergeable="$(gh pr view "$pr_number" --json mergeable --jq .mergeable)"
        if [ "$pr_title" = "$title" ] && [ "$pr_mergeable" != "CONFLICTING" ]; then
            log "$name: PR #$pr_number already open for $latest"
            return 0
        fi
    fi

    # (Re)build the branch from main so it never conflicts with earlier upgrades.
    git fetch -q origin main
    git checkout -q -B "$branch" origin/main
    sed -i "s|^ARG ${varg}=.*|ARG ${varg}=${latest}|; s|^ARG ${sarg}=.*|ARG ${sarg}=${sum}|" "$DOCKERFILE"
    [ "$(dockerfile_arg "$varg")" = "$latest" ] || die "failed to update $varg in $DOCKERFILE"
    [ "$(dockerfile_arg "$sarg")" = "$sum" ] || die "failed to update $sarg in $DOCKERFILE"
    local line
    line="- $(date -u +%Y-%m-%d): ${name} ${current} → ${latest} ([source](${notes}))"
    awk -v entry="$line" '{ print } /^<!-- upgrades -->$/ { print entry }' CHANGELOG.md > CHANGELOG.md.tmp
    mv CHANGELOG.md.tmp CHANGELOG.md
    grep -qF -- "${name} ${current} → ${latest}" CHANGELOG.md || die "failed to update CHANGELOG.md"

    git add "$DOCKERFILE" CHANGELOG.md
    git -c user.name="beeper-template-bot" -c user.email="41898282+github-actions[bot]@users.noreply.github.com" \
        commit -q -m "$title" -m "${varg}=${latest}" -m "${sarg}=${sum}" -m "Source: ${notes}"
    git push -q --force origin "$branch"

    local body
    body="$(cat <<EOF
Automated upgrade of **${name}** from \`${current}\` to \`${latest}\` (${kind}).

- Source: ${notes}
- Checksum (published by Beeper / recorded by GitHub): \`${sum}\`

CI builds the image (the build fails if the download doesn't match the checksum) and runs \`scripts/test-local.sh\`: boot, private-network listener, API auth, sign-in helpers.
$( [ "$kind" = major ] && echo "
**Major version: not auto-merged.** Check for breaking changes, then merge by hand." || echo "
Auto-merge is on: this PR merges once CI passes, and Railway then offers the update to template users." )
EOF
)"
    if [ -n "$pr_number" ]; then
        gh pr edit "$pr_number" --title "$title" --body "$body" >/dev/null
        log "$name: updated PR #$pr_number"
    else
        gh pr create --base main --head "$branch" --title "$title" --body "$body" >/dev/null
        pr_number="$(gh pr list --head "$branch" --state open --json number --jq '.[0].number')"
        log "$name: opened PR #$pr_number"
    fi

    if [ "$kind" = major ]; then
        gh pr edit "$pr_number" --add-label major-upgrade >/dev/null || log "could not add the major-upgrade label"
        gh pr merge "$pr_number" --disable-auto >/dev/null 2>&1 || true
    else
        gh pr merge "$pr_number" --auto --squash >/dev/null
        log "$name: auto-merge enabled on PR #$pr_number"
    fi
    git checkout -q main 2>/dev/null || git checkout -q --detach origin/main
}

command -v gh >/dev/null || die "gh is required"
command -v jq >/dev/null || die "jq is required"
[ "${DRY_RUN:-0}" = 1 ] || [ -n "${GH_TOKEN:-}" ] || die "GH_TOKEN is required (or DRY_RUN=1)"

components=("$@")
[ ${#components[@]} -gt 0 ] || components=(server cli)
for c in "${components[@]}"; do
    upgrade "$c"
done
