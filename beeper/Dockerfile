# Beeper Server (headless Beeper) for Railway, reached privately by the other
# services of the same Railway project (http://<service>.railway.internal:23373).
#
# No official image exists: Beeper ships Beeper Server as a Linux archive. This
# file downloads it from Beeper and checks it against the published checksum,
# plus the Beeper CLI for the one-time sign-in. Nothing else runs here.
# Recipe adapted from github.com/aorizondo/beeper-server-docker (MIT), without
# bbctl, Node.js and beeper-mcp.
#
# Bump each version together with its checksum (scripts/upstream-upgrade.sh does
# it daily):
#   Beeper Server: https://api.beeper.com/desktop/update-feed.json?bundleID=com.automattic.beeper.server&platform=linux&channel=stable&arch=x64
#   Beeper CLI:    https://github.com/beeper/cli/releases (asset digest)
ARG BEEPER_VERSION=4.3.462
ARG BEEPER_SHA512=0yqLJdKckoLg5pPXHYx2vrAM9aw+H8EBzSB49GN9WYjZsCvYJC1tXR/hzLitiDj225D9/L0E4ZLlL1V3eP7m+w==
ARG BEEPER_CLI_VERSION=0.6.10
ARG BEEPER_CLI_SHA256=6fd6d329dd1140759f30e329cb312429bc5e8c8c1ed4986c4d88986fa6d9fd64

FROM debian:bookworm-slim

ARG BEEPER_VERSION
ARG BEEPER_SHA512
ARG BEEPER_CLI_VERSION
ARG BEEPER_CLI_SHA256

LABEL org.opencontainers.image.title="beeper-server-railway" \
      org.opencontainers.image.description="Beeper Server (headless Beeper) for Railway, private network only" \
      org.opencontainers.image.source="https://github.com/lludol/beeper-server-railway" \
      org.opencontainers.image.licenses="MIT" \
      io.beeper.server-version="${BEEPER_VERSION}" \
      io.beeper.cli-version="${BEEPER_CLI_VERSION}"

RUN apt-get update \
 && apt-get install -y --no-install-recommends ca-certificates curl openssl tini libsecret-1-0 libglib2.0-0 \
 && rm -rf /var/lib/apt/lists/*

RUN curl -fsSL -o /tmp/server.tgz "https://beeper-desktop.download.beeper.com/builds/beeper-server-${BEEPER_VERSION}-linux-x64.tar.gz" \
 && test "$(openssl dgst -sha512 -binary /tmp/server.tgz | base64 -w0)" = "$BEEPER_SHA512" \
 && mkdir -p /opt/beeper && tar -xzf /tmp/server.tgz -C /opt/beeper --strip-components=1 && rm /tmp/server.tgz \
 && ln -s /opt/beeper/beeper-server /usr/local/bin/beeper-server

RUN curl -fsSL -o /tmp/cli.tgz "https://github.com/beeper/cli/releases/download/v${BEEPER_CLI_VERSION}/beeper-cli-${BEEPER_CLI_VERSION}-linux-x64.tar.gz" \
 && echo "${BEEPER_CLI_SHA256}  /tmp/cli.tgz" | sha256sum -c - \
 && mkdir -p /tmp/cli && tar -xzf /tmp/cli.tgz -C /tmp/cli --no-same-owner --warning=no-unknown-keyword \
 && install -m 0755 /tmp/cli/bin/beeper /usr/local/bin/beeper && rm -rf /tmp/cli /tmp/cli.tgz

COPY start.sh /opt/railway/start.sh
COPY beeper-login.sh /usr/local/bin/beeper-login
COPY beeper-token.sh /usr/local/bin/beeper-token
COPY beeper-cli.sh /usr/local/bin/beeper-cli
RUN chmod 0755 /opt/railway/start.sh /usr/local/bin/beeper-login /usr/local/bin/beeper-token /usr/local/bin/beeper-cli \
 && groupadd --gid 10001 beeper \
 && useradd --uid 10001 --gid beeper --home-dir /data --no-create-home --shell /usr/sbin/nologin beeper \
 && mkdir -p /data && chown 10001:10001 /data

# Everything Beeper keeps (database, encryption keys, CLI sign-in) lives on the
# /data volume. Treat it like a password store.
ENV HOME=/data XDG_CACHE_HOME=/data/cache PORT=23373
WORKDIR /data

# Client API (/v1), MCP (/v0/mcp) and WebSocket events (/v1/ws). Private network only.
EXPOSE 23373

# -g: signals go to the whole process group (start.sh and Beeper Server).
ENTRYPOINT ["/usr/bin/tini", "-g", "--"]
CMD ["/opt/railway/start.sh"]
