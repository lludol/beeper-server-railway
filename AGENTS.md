# AGENTS.md

Guide for coding agents working on this repository.

## What it is

A Railway template that runs Beeper Server (headless Beeper) as one private service. The repo ships only the recipe: Beeper's software is downloaded at build time and checked against its checksum. Never commit Beeper binaries, tokens, `.env` files or anything from a `/data` volume.

## Layout

- `beeper/`: the service (Railway root directory). `Dockerfile` (pinned `BEEPER_VERSION` + `BEEPER_SHA512`, `BEEPER_CLI_VERSION` + `BEEPER_CLI_SHA256`), `start.sh` (chown `/data`, drop to uid 10001, `beeper-server --host=::`, ACTION NEEDED hint), helpers `beeper-login.sh`, `beeper-token.sh`, `beeper-cli.sh` (installed without `.sh` in `/usr/local/bin`).
- `.railway/railway.ts`: Railway IaC, mirrors the published template's settings (no public domain, healthcheck `/v1/info`, daily volume backups). `template.json` + `overview.md`: template listing.
- `assets/`: template icon (`icon.svg` source, `icon.png` 512 px) and the service icon (`services/beeper.png`).
- `scripts/test-local.sh`: Docker smoke test (CI job `test`). `scripts/upstream-upgrade.sh`: daily version bumps (workflow `upstream-upgrades.yml`, secret `UPGRADE_BOT_TOKEN`).
- `CHANGELOG.md`: user-facing; upgrade lines are inserted under `<!-- upgrades -->`.

## Rules

- The service stays private: no public domain in `railway.ts`, and the README keeps its warning. Bind to `::` (Railway's private network needs it).
- Bump a version only together with its checksum from the publisher (Beeper's update feed for the server, the GitHub release asset digest for the CLI).
- Shell scripts are POSIX `sh` in `beeper/` and bash in `scripts/`; both must pass `shellcheck`.
- Before merging: `npm ci && npm run check:iac` and `scripts/test-local.sh` (needs Docker). CI runs both; `main` requires the `lint` and `test` checks.
- Keep README, `.railway/overview.md` and `.env.example` in sync when variables or setup steps change.
