// Railway Infrastructure as Code for beeper-server-railway.
//
// One service from this repository, with NO public domain:
//
//   beeper   Beeper Server (headless Beeper): Client API (/v1), MCP (/v0/mcp)
//            and WebSocket events (/v1/ws) on port 23373, data on a volume (/data).
//
// Other services of the same project reach it at
// http://${{beeper.RAILWAY_PRIVATE_DOMAIN}}:23373 with a Bearer token (beeper-token).
// Mirrors the service settings of the published Railway template.

import { defineRailway, github, project, service, volume } from "railway/iac";

const REPO = "lludol/beeper-server-railway";
const BRANCH = "main";

const BEEPER_PORT = "23373";

export default defineRailway(() => {
  const beeperData = volume("beeper-data");

  const beeper = service("beeper", {
    source: github(REPO, { branch: BRANCH, rootDirectory: "/beeper" }),
    build: {
      builder: "DOCKERFILE",
      dockerfilePath: "Dockerfile",
      watchPatterns: ["/beeper/**"],
    },
    // /v1/info answers without a token, signed in or not. Railway probes PORT
    // from inside its network; no public domain needed.
    healthcheck: "/v1/info",
    healthcheckTimeout: 300,
    deploy: {
      restartPolicyType: "ON_FAILURE",
      restartPolicyMaxRetries: 10,
    },
    // The volume holds the sign-in and the encryption keys of every chat.
    // Daily backups are the way back after a bad upgrade.
    volumeMounts: {
      "/data": { ...beeperData, backupSchedules: ["DAILY"] },
    },
    env: {
      PORT: {
        value: BEEPER_PORT,
        description: "Port of the Beeper Client API, MCP and events (private network). Also used by the Railway healthcheck.",
      },
    },
  });

  return project("beeper-server-railway", {
    variables: {
      ignore: ["RAILWAY_*"],
    },
    resources: [beeper, beeperData],
  });
});
