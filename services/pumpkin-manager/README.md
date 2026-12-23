# pumpkin-manager

Cloud Run management API for on-demand Pumpkin Minecraft sessions on GKE (`gcp-pumpkin`).

## Endpoints

- `GET /healthz`: unauthenticated liveness check returning `{"status":"ok"}`.
- `GET /v1/status`: authenticated player endpoint (read-only). Reports `offline`, `starting`, `online`, or `failed` and performs a Minecraft Java Edition Server List Ping (SLP) probe before returning the current external `host`, `port`, and `address`.
- `POST /v1/start`: authenticated player endpoint (idempotent, rate-limited). Ensures `Service/pumpkin-public` exists and scales `StatefulSet/pumpkin` to `1`. Never resets an active startup session or exposes internal cluster details.
- `POST /internal/cleanup`: authenticated Cloud Scheduler endpoint only. Deletes `Service/pumpkin-public` after scale-down to zero or a confirmed startup timeout, while protecting active sessions, startup grace periods, in-flight starts, and unmanaged Services.

## Configuration

| Variable | Required | Default | Description |
| --- | --- | --- | --- |
| `PORT` | no | `8080` | HTTP listen port |
| `KUBE_API_URL` | yes | — | GKE Kubernetes API base URL |
| `KUBE_NAMESPACE` | no | `gcp-pumpkin` | Target Kubernetes namespace |
| `KUBE_STATEFULSET_NAME` | no | `pumpkin` | Target StatefulSet name |
| `KUBE_POD_LABEL_SELECTOR` | no | `app.kubernetes.io/name=pumpkin` | Pod selector for readiness inspection |
| `KUBE_PUBLIC_SERVICE_NAME` | no | `pumpkin-public` | Managed temporary LoadBalancer Service name |
| `KUBE_CA_CERT_FILE` | no | — | Optional CA bundle file for Kubernetes API TLS |
| `KUBE_CA_CERT_PEM` | no | — | Optional inline CA PEM for Kubernetes API TLS |
| `KUBE_BEARER_TOKEN` | no | — | Optional static bearer token (falls back to GCP metadata server) |
| `KUBE_BEARER_TOKEN_FILE` | no | — | Optional bearer token file path |
| `MINECRAFT_PORT` | no | `25565` | Minecraft Java TCP port |
| `PLAYER_OIDC_ISSUER` | no | `https://accounts.google.com` | OIDC issuer for player ID tokens |
| `PLAYER_OIDC_AUDIENCE` | yes | — | Expected OIDC audience (Google OAuth Web Client ID) |
| `FIRESTORE_PROJECT_ID` | yes | — | GCP project ID hosting the Firestore player allowlist database |
| `FIRESTORE_DATABASE` | no | `(default)` | Firestore database name |
| `FIRESTORE_PLAYERS_COLLECTION` | no | `players` | Firestore collection storing per-player `enabled` documents |
| `FIRESTORE_ENDPOINT` | no | `https://firestore.googleapis.com` | Optional Firestore REST API base URL override |
| `SCHEDULER_OIDC_ISSUER` | no | `https://accounts.google.com` | OIDC issuer for Cloud Scheduler tokens |
| `SCHEDULER_OIDC_AUDIENCE` | yes | — | Expected audience for Cloud Scheduler OIDC tokens |
| `SCHEDULER_SA_EMAIL` | yes | — | Authorized Cloud Scheduler service account email |
| `ALLOWED_WEB_ORIGIN` | no | — | Allowed browser origin for CORS headers |
| `STARTUP_TIMEOUT` | no | `10m` | Maximum startup duration before reporting failure and cleaning up |
| `STARTUP_GRACE_PERIOD` | no | `5m` | Minimum age during which active startups are never cleaned up |
| `START_IN_FLIGHT_GRACE` | no | `30s` | Grace window protecting a newly created Service before StatefulSet scale completes |
| `ORPHAN_DELETION_THRESHOLD` | no | `5m` | Duration after which a stuck `deletionTimestamp` emits an orphan warning |
| `MC_PROBE_TIMEOUT` | no | `2s` | Timeout for active Minecraft Java SLP TCP probes |
| `START_RATE_LIMIT_PER_MINUTE` | no | `6` | Per-player `POST /v1/start` requests allowed per minute |

## Local Testing

```bash
cd services/pumpkin-manager
go vet ./...
go test -race -v ./...
```
