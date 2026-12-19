# Deploy and Host Beeper Server (Private) on Railway

[![Deploy on Railway](https://railway.com/button.svg)](https://railway.com/deploy/beeper-server-private?referralCode=QV1IIe&utm_medium=integration&utm_source=template&utm_campaign=generic)

Template: [railway.com/deploy/beeper-server-private](https://railway.com/deploy/beeper-server-private?referralCode=QV1IIe&utm_medium=integration&utm_source=template&utm_campaign=generic)

[Beeper](https://www.beeper.com) puts your chat networks (WhatsApp, LinkedIn, Instagram, Telegram, Signal and more) in one inbox. **Beeper Server** is its headless edition: no window, just the Beeper Client API, an MCP server and live events. This template runs it 24/7 on Railway so your automations, AI agents and internal tools can read your chats **over Railway's private network**, whether your own computers are on or off.

## About Hosting Beeper Server (Private)

The template deploys one service:

- **beeper**: Beeper Server, downloaded from Beeper and checked against its published checksum, plus the Beeper CLI for the one-time sign-in. Its data (sign-in, encryption keys, chat index) lives on a volume, backed up daily.

The service has **no public domain**. Other services in the same Railway project reach it at `http://beeper.railway.internal:23373` with a token; nothing outside the project can.

## Common Use Cases

- Feed new messages into your CRM or helpdesk automatically
- Give an AI agent (n8n, a self-hosted agent, an MCP client) read access to your chats
- Search and archive conversations across all your networks
- Run reply workflows that keep going while your laptop is closed

## Dependencies for Beeper Server (Private) Hosting

- [Beeper Server](https://github.com/beeper/cli/blob/main/packages/cli/docs/setup.md), latest stable release
- [Beeper CLI](https://github.com/beeper/cli), latest stable release
- A Beeper account, with your chat networks connected

### Deployment Dependencies

- A [Beeper](https://www.beeper.com) account, and **another device already signed in** (Beeper Desktop or the phone app) to approve the new server once. No other device? Your Beeper recovery key works too.
- The [Railway CLI](https://docs.railway.com/guides/cli) to open the service's shell once (`railway ssh`).
- Something in the same Railway project that talks to it: your own app, n8n, an agent, an MCP client.

### Implementation Details

```
your service --HTTP, private network, Bearer token--> beeper:23373
  /v1      Client API (chats, messages, search, accounts)
  /v0/mcp  MCP server (Streamable HTTP)
  /v1/ws   live events (message.upserted, chat.upserted, ...)
```

- Beeper Server listens on `::` (IPv4 and IPv6), so every service on Railway's private network can reach it.
- It starts as root only to give the volume to an unprivileged user (uid 10001), then runs as that user.
- No official Beeper Server image exists: `beeper/Dockerfile` downloads Beeper's own release and the build fails if the checksum doesn't match. Nothing else is installed.

## Why Deploy Beeper Server (Private) on Railway?

Railway is a singular platform to deploy your infrastructure stack. Railway will host your infrastructure so you don't have to deal with configuration, while allowing you to vertically and horizontally scale it.

By deploying Beeper Server (Private) on Railway, you are one step closer to supporting a complete full-stack application with minimal burden. Host your servers, databases, AI agents, and more on Railway.

---

## Setup in 4 steps

**1. Deploy.** Click **Deploy**; there are no variables to fill in. The first build takes 2–4 minutes. The logs then show:

```
[beeper] ACTION NEEDED: sign this Beeper Server in to your Beeper account.
[beeper]   railway ssh --service <this service>
[beeper]   beeper-login you@example.com
```

**2. Sign in.** From your computer, link the project and open the service's shell:

```sh
railway link            # pick this project
railway ssh --service beeper
```

Then, in that shell:

```sh
beeper-login you@example.com
```

Beeper emails you a code: type it in. Beeper then asks you to confirm the new device from another signed-in Beeper app: compare the emojis and confirm on both sides. No other device? See `beeper-cli verify --help` for the recovery-key option.

**3. Check your networks.**

```sh
beeper-cli accounts
```

Networks connected through Beeper's cloud show up by themselves. One missing? Add it here with `beeper-cli accounts add`.

**4. Get the token for your clients.**

```sh
beeper-token
```

Paste it into your client as a secret, never into chat or git. It gives full access to your chats (read **and** send).

## Connect a client

From any service in **the same project and environment** (private networking doesn't cross projects):

| Setting | Value |
|---|---|
| Base URL | `http://${{beeper.RAILWAY_PRIVATE_DOMAIN}}:${{beeper.PORT}}` (= `http://beeper.railway.internal:23373`) |
| Header | `Authorization: Bearer <beeper-token>` |
| REST API | `/v1/...`, e.g. `GET /v1/accounts`, `GET /v1/chats/search`, `GET /v1/messages/search`. Full spec: `GET /v1/spec` |
| MCP (Streamable HTTP) | `/v0/mcp`, same header |
| Live events | WebSocket `/v1/ws`, same header |

```sh
curl -H "Authorization: Bearer $BEEPER_TOKEN" http://beeper.railway.internal:23373/v1/accounts
```

Some runtimes refuse private addresses by default; allow them for this host. For example, a self-hosted [Executor](https://executor.sh) needs `EXECUTOR_APPS_ALLOW_PRIVATE_FETCH=true`.

API reference: [developers.beeper.com/desktop-api](https://developers.beeper.com/desktop-api).

### Known limitations

- **No drafts.** Setting a chat draft through the API only works in Beeper Desktop: the server accepts the request, but there is no app window to place the draft in.
- **No OAuth sign-in for MCP clients.** Approving an OAuth client needs the desktop app's window, so connect clients with the token header instead.
- **No read-only token.** Creating limited tokens also needs the desktop window; the CLI's token has full access. Limit what your client may do in the client itself.
- **The MCP server can't be turned off.** Beeper Server always serves it, behind the same token as the API.

---

## Railway variables

Nothing to change.

| Variable | Use |
|---|---|
| `PORT` | Port of the API, MCP and events (`23373`). Also used by the Railway healthcheck (`/v1/info`). |

---

## Security

> **Warning: keep it private.** This template has no public domain on purpose. Whoever holds the token can read **and send** in every chat of your Beeper account, and Beeper itself warns against exposing this API to the internet. Don't click **Generate Domain** on this service. If a tool outside Railway really needs it, put an access layer in front (for example Cloudflare Access or Tailscale), never the bare port.

- **No public endpoint.** Only services in the same project and environment can connect, and every route except `/v1/info` needs the token.
- **Same project = same trust.** Anything you add to this project's environment can reach the server; it still needs the token.
- **The volume is a password store.** It holds your sign-in and the encryption keys of your chats. Don't share backups.
- **The token lives in `/data/.beeper/config.json`** on the volume. `beeper-token` prints it; signing in again (`beeper-login`) replaces it, so update your clients afterwards.
- **Runs as an unprivileged user** (uid 10001); only `tini` runs as root.
- **Downloads are pinned.** Each version is checked against the checksum Beeper publishes (server) or GitHub records (CLI).
- **Unofficial.** Use it with your own account, and follow Beeper's terms and each network's rules.

---

## Cost estimate

Hobby plan ($5/month including $5 of usage), billed per minute:

| Item | Monthly |
|---|---|
| beeper (0.3–1 GB RAM, light CPU) | $3–10 |
| volume (~1 GB) + daily backups | $0.30–1 |
| **Total** | **≈ $5–11** |

RAM grows with the number of networks and the size of your history.

---

## Upgrades

- **Checked daily.** New stable Beeper Server and Beeper CLI releases are picked up automatically, with the checksum the publisher gives.
- **Tested first.** Each upgrade builds the image and passes the test suite (boot, private-network listener, token-gated API and MCP, sign-in helpers, restart) before it's published. Major versions are reviewed by hand.
- **You choose when.** Railway shows **update available** on your project; apply it when you like. See the [changelog](https://github.com/lludol/beeper-server-railway/blob/main/CHANGELOG.md).
- **You stay signed in.** The sign-in and keys stay on the volume across upgrades.

### Backups

The **beeper** volume is backed up **daily**. Check **beeper → Backups** shows **Daily** and enable it if not. To roll back an upgrade, restore the backup from before it, then **Rollback** to the previous deployment.

---

## Troubleshooting

**`ACTION NEEDED` in the logs:** the server isn't signed in yet. Do steps 2–3 of the setup.

**`railway ssh` asks for an SSH key:** follow its prompt (`railway ssh keys add`), then run it again.

**The emoji check never shows up:** keep Beeper open on your other device, then run `beeper-login` again. Or use your recovery key (`beeper-cli verify --help`).

**Your client gets `401`:** the token is missing or old. Run `beeper-token` again and update the client (signing in again replaces the token).

**Your client can't connect at all:** it must run in the same Railway project **and** environment, and use `http://` (not `https://`) with port `23373`. Check your client's runtime allows private addresses.

**A network is missing from `beeper-cli accounts`:** add it with `beeper-cli accounts add`.

**The deploy fails its healthcheck:** open the logs; Beeper Server prints why it couldn't start. A redeploy fixes a failed download.

**Build says "No start command detected" (Railpack):** you pointed an existing service at this repo instead of deploying the template, so it builds the repo root. In the service's **Settings**, set **Root Directory** to `/beeper` (the Dockerfile is then picked up), **Healthcheck Path** to `/v1/info`, and add the variable `PORT=23373`. Then deploy the latest commit: a plain **Redeploy** reuses the old settings.

## License

[MIT](https://github.com/lludol/beeper-server-railway/blob/main/LICENSE). `beeper/Dockerfile` is adapted from [aorizondo/beeper-server-docker](https://github.com/aorizondo/beeper-server-docker) (MIT). Beeper Server, the Beeper CLI and the Beeper logo in `assets/services/` belong to Beeper; this repository ships only the recipe that downloads them. Not affiliated with Beeper.
