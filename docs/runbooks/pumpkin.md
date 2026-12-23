# PumpkinMC On-Demand Server Runbook

Operational and player guide for the on-demand PumpkinMC Minecraft: Java Edition server on GKE Autopilot (`gcp-pumpkin` in `europe-west10`).

## Architecture Overview

- Static management page: hosted directly from one dedicated Cloud Storage bucket (`https://storage.googleapis.com/<project_id>-web/index.html`) with no Cloud Run frontend, no permanent web load balancer, and no reserved external IP. See [web/pumpkin/README.md](../../web/pumpkin/README.md) for static asset deployment.
- Management API (`pumpkin-manager`): Cloud Run service scaled to `0` minimum instances. Verifies Google OIDC ID tokens independently of CORS, checks player authorization in Cloud Firestore (`players/<lowercase-email>` with `enabled: true` in the `(default)` Native database), and communicates with the GKE Autopilot cluster via its DNS control plane endpoint.
- Game workload: `StatefulSet/pumpkin` in namespace `gcp-pumpkin` (`minReplicas: 0`, `maxReplicas: 1`), backed by persistent volume claim `pumpkin-data`, `AutoscalingMetric/pumpkin-players`, and `HorizontalPodAutoscaler/pumpkin`.
- Ephemeral game endpoint: `Service/pumpkin-public` (`type: LoadBalancer`, TCP port `25565`) created only while a session is starting or online, and deleted by an authenticated Cloud Scheduler cleanup job after scale-down or confirmed failed startup.

## 1. Player Instructions

No VPN, tunnel client, or Google Cloud credentials are required.

### Starting and Joining the Server

1. Open the management page in a desktop or mobile browser:
   ```text
   https://storage.googleapis.com/<project_id>-web/index.html
   ```
2. Sign in with your invited Google account using the Sign in with Google button.
   - Make sure your browser allows Google Sign-In (`accounts.google.com`).
   - Your sign-in token is kept in browser memory only and is cleared when you sign out or close the tab.
3. Check the server status:
   - Offline: click Start Server to bring the server online.
   - Starting: the page automatically refreshes every 5 seconds and shows startup progress (`Provision server pod` -> `Allocate public IP` -> `Start Minecraft world`). Cold starts normally take 1 to 3 minutes.
   - Online: the temporary connection address (`<ip>:25565`) appears in the Server Address box.
   - Failed: read the diagnostic message and click Retry Start. If the problem persists, contact the operator.
4. Click Copy Address to copy the `<ip>:25565` address.
   - Each new session receives a fresh temporary IP address. Always check the management page for the current address instead of reusing an old IP.
5. Open unmodified Minecraft: Java Edition:
   - Select Multiplayer -> Direct Connection (or edit an existing saved server entry).
   - Paste the copied `<ip>:25565` address.
   - Click Join Server.

### What to Expect During Idle Shutdown

- Startup grace period: if nobody joins within roughly 5 minutes after the server finishes starting, it shuts down automatically.
- Inactivity shutdown: once the last player disconnects, the server remains online for roughly 5 minutes. Reconnecting before that 5-minute window expires resets the idle timer.
- World saving: when the idle window finishes, PumpkinMC saves the world to persistent storage (`pumpkin-data`), scales down to 0 replicas, and releases the temporary public IP address.
- Playing again later: return to the management page, sign in, and click Start Server. Your world and progress are preserved across shutdowns.

## 2. Player Invitation and Revocation Procedure

Management API authorization is stored in Google Cloud Firestore in the `(default)` Native database under the `players` collection. Each invited player has a document at `players/<lowercase-email>` with a boolean field `enabled: true`. Keeping player records in Firestore ensures zero player emails appear in Git or OpenTofu state.

If you also enable the in-game whitelist in `/pumpkin/pumpkin.toml`, manage `/pumpkin/whitelist.json` on the `pumpkin-data` volume alongside Firestore access.

### Inviting a Player

1. Collect the player's Google email address (lowercased) for the management page (and their Minecraft: Java Edition username / UUID if you enable the in-game whitelist).
2. Create the player document `players/<lowercase-email>` with `enabled: true` in the `(default)` Native Firestore database:
   - GCP Console: open Firestore -> `(default)` database -> Data -> `players` collection (create the collection if this is the first player) -> Add document -> set Document ID to `<lowercase-email>` -> add field `enabled`, type `boolean`, value `true` -> Save.
   - Or via the Firestore REST API using `gcloud` credentials:
     ```bash
     export PUMPKIN_PROJECT_ID="<pumpkin-project-id>"
     export PLAYER_EMAIL="player@example.com"

     curl -fsS -X PATCH \
       -H "Authorization: Bearer $(gcloud auth print-access-token)" \
       -H "Content-Type: application/json" \
       "https://firestore.googleapis.com/v1/projects/${PUMPKIN_PROJECT_ID}/databases/(default)/documents/players/${PLAYER_EMAIL}" \
       -d '{"fields":{"enabled":{"booleanValue":true}}}'
     ```
3. If the project's Google OAuth Consent Screen is in Testing mode, add the player's Google email under Google Auth Platform -> Audience -> Test users so Google Sign-In issues an ID token for their account.
4. If the in-game whitelist is enabled in `/pumpkin/pumpkin.toml`, add the player to `/pumpkin/whitelist.json` on the `pumpkin-data` volume (for example while `pumpkin-0` is running):
   ```bash
   kubectl -n gcp-pumpkin exec -it statefulset/pumpkin -c pumpkin -- \
     sh -ceu 'cat /pumpkin/whitelist.json'
   ```
   Update `whitelist.json` with the player's UUID and username and reload or restart the server if needed.
5. Share the GCS management page URL (`https://storage.googleapis.com/<project_id>-web/index.html`) and Section 1 instructions with the player.

### Revoking a Player

1. Disable or delete the player document in Firestore `(default)` database:
   - GCP Console: open Firestore -> `(default)` database -> Data -> `players` -> `<lowercase-email>` -> set `enabled` to `false` (or delete the document).
   - Or via the Firestore REST API:
     ```bash
     export PUMPKIN_PROJECT_ID="<pumpkin-project-id>"
     export PLAYER_EMAIL="player@example.com"

     # Disable while keeping the audit record:
     curl -fsS -X PATCH \
       -H "Authorization: Bearer $(gcloud auth print-access-token)" \
       -H "Content-Type: application/json" \
       "https://firestore.googleapis.com/v1/projects/${PUMPKIN_PROJECT_ID}/databases/(default)/documents/players/${PLAYER_EMAIL}" \
       -d '{"fields":{"enabled":{"booleanValue":false}}}'

     # Or delete the document entirely:
     curl -fsS -X DELETE \
       -H "Authorization: Bearer $(gcloud auth print-access-token)" \
       "https://firestore.googleapis.com/v1/projects/${PUMPKIN_PROJECT_ID}/databases/(default)/documents/players/${PLAYER_EMAIL}"
     ```
   Revocation takes effect immediately on the next API request with no Cloud Run redeployment, because `pumpkin-manager` reads the `players/<lowercase-email>` document on every request.
2. If the Google OAuth Consent Screen is in Testing mode, optionally remove the player from Test users.
3. If the in-game whitelist is enabled, remove the player from `/pumpkin/whitelist.json` (and kick the player if currently connected).
4. Confirm revocation:
   - Using the revoked account (or a non-allowlisted Google ID token), verify both `GET /v1/status` and `POST /v1/start` return HTTP `403`:
     ```bash
     curl -i -H "Authorization: Bearer ${REVOKED_ID_TOKEN}" \
       "${API_BASE_URL}/v1/status"

     curl -i -X POST -H "Authorization: Bearer ${REVOKED_ID_TOKEN}" \
       "${API_BASE_URL}/v1/start"
     ```
   - Confirm `StatefulSet/pumpkin` remains at `0` replicas and `Service/pumpkin-public` is not created:
     ```bash
     kubectl -n gcp-pumpkin get statefulset/pumpkin svc
     ```
   - If the in-game whitelist is enabled, confirm the removed Minecraft account is rejected when attempting to join `<ip>:25565`.

## 3. Public GCS Bucket Policy Verification and Rollback

Organization-wide `storage.publicAccessPrevention` (`enforced`), `storage.uniformBucketLevelAccess` (`enforced`), and `iam.allowedPolicyMemberDomains` remain active across the organization, OpenTofu state, saved plans, backups, and all unrelated projects.

Only the dedicated Pumpkin project relaxes project-level `storage.publicAccessPrevention` and `iam.allowedPolicyMemberDomains` so the single named website bucket (`<project_id>-web`) can grant `roles/storage.objectViewer` to `allUsers`. A custom organization policy constraint (`custom.pumpkinEnforceNonWebPap`) blocks creating or updating any other bucket in the Pumpkin project without enforced public access prevention.

### Pre-Deployment Bucket Inventory

Run this inventory before relaxing any project-level policy:

```bash
export PUMPKIN_PROJECT_ID="<pumpkin-project-id>"
export WEB_BUCKET="${PUMPKIN_PROJECT_ID}-web"

gcloud storage buckets list \
  --project="${PUMPKIN_PROJECT_ID}" \
  --format="table(name,location,public_access_prevention,uniform_bucket_level_access)"

for bucket in $(gcloud storage buckets list --project="${PUMPKIN_PROJECT_ID}" --format="value(name)"); do
  echo "=== ${bucket} ==="
  gcloud storage buckets get-iam-policy "gs://${bucket}"
done
```

Confirm before proceeding:

- Every non-web bucket in the project (including world import buckets) explicitly sets `publicAccessPrevention: enforced` and `uniformBucketLevelAccess: true`.
- No non-web bucket has `allUsers` or `allAuthenticatedUsers` IAM bindings.
- If any non-web bucket still inherits public access prevention, enforce it explicitly first:
  ```bash
  gcloud storage buckets update "gs://<non-web-bucket>" --public-access-prevention
  ```

### Verifying Effective Policies and the Custom Constraint

1. Check effective org policies on the Pumpkin project:
   ```bash
   gcloud org-policies describe storage.publicAccessPrevention \
     --project="${PUMPKIN_PROJECT_ID}" --effective

   gcloud org-policies describe storage.uniformBucketLevelAccess \
     --project="${PUMPKIN_PROJECT_ID}" --effective

   gcloud org-policies describe iam.allowedPolicyMemberDomains \
     --project="${PUMPKIN_PROJECT_ID}" --effective

   gcloud org-policies describe custom.pumpkinEnforceNonWebPap \
     --project="${PUMPKIN_PROJECT_ID}" --effective
   ```
2. Verify anonymous users can read website assets but cannot upload or delete objects:
   ```bash
   # Expect HTTP 200
   curl -fsSI "https://storage.googleapis.com/${WEB_BUCKET}/index.html"

   # Expect HTTP 401/403
   curl -i -X PUT -d "denied" "https://storage.googleapis.com/${WEB_BUCKET}/anon-test.txt"
   curl -i -X DELETE "https://storage.googleapis.com/${WEB_BUCKET}/index.html"
   ```
3. Run a controlled negative test proving `custom.pumpkinEnforceNonWebPap` blocks making a second bucket public:
   ```bash
   TEST_BUCKET="${PUMPKIN_PROJECT_ID}-pap-negtest-$(date +%s)"

   # Must fail with FAILED_PRECONDITION / custom constraint violation:
   gcloud storage buckets create "gs://${TEST_BUCKET}" \
     --project="${PUMPKIN_PROJECT_ID}" \
     --location=europe-west10 \
     --uniform-bucket-level-access \
     --no-public-access-prevention
   ```
   Also verify updating an existing non-web bucket (or a temporary bucket created with `--public-access-prevention`) to disable PAP is rejected:
   ```bash
   gcloud storage buckets create "gs://${TEST_BUCKET}" \
     --project="${PUMPKIN_PROJECT_ID}" \
     --location=europe-west10 \
     --uniform-bucket-level-access \
     --public-access-prevention

   # Must fail with custom.pumpkinEnforceNonWebPap violation:
   gcloud storage buckets update "gs://${TEST_BUCKET}" --no-public-access-prevention

   # Clean up the temporary test bucket:
   gcloud storage buckets delete "gs://${TEST_BUCKET}"
   ```

### Rollback Procedure (Re-Enforcing Strict Org Policies)

Use this procedure to immediately revoke public access and restore strict project-level enforcement of `storage.publicAccessPrevention` and `iam.allowedPolicyMemberDomains`:

1. Remove the anonymous object viewer binding and enforce PAP on the website bucket:
   ```bash
   export PUMPKIN_PROJECT_ID="<pumpkin-project-id>"
   export WEB_BUCKET="${PUMPKIN_PROJECT_ID}-web"

   gcloud storage buckets remove-iam-policy-binding "gs://${WEB_BUCKET}" \
     --member="allUsers" \
     --role="roles/storage.objectViewer"

   gcloud storage buckets update "gs://${WEB_BUCKET}" \
     --public-access-prevention
   ```
2. Delete the project-level org policy overrides so organization-level enforcement is immediately inherited:
   ```bash
   gcloud org-policies delete storage.publicAccessPrevention \
     --project="${PUMPKIN_PROJECT_ID}"

   gcloud org-policies delete iam.allowedPolicyMemberDomains \
     --project="${PUMPKIN_PROJECT_ID}"
   ```
3. Verify effective policies are restored and public reads now fail with HTTP `403`:
   ```bash
   gcloud org-policies describe storage.publicAccessPrevention \
     --project="${PUMPKIN_PROJECT_ID}" --effective

   gcloud org-policies describe iam.allowedPolicyMemberDomains \
     --project="${PUMPKIN_PROJECT_ID}" --effective

   curl -i "https://storage.googleapis.com/${WEB_BUCKET}/index.html"
   ```
4. Reconcile Git and OpenTofu state by removing the project-level policy overrides from `opentofu/gcp/3-projects/` and the `allUsers` bucket IAM binding from `opentofu/gcp/4-app-infra/pumpkin/`, then apply through the standard Cloud Build approval pipeline.

## 4. Idle Cleanup and Orphaned Resource Recovery

### Expected Maximum Cleanup Delay

After the last player disconnects, automatic resource teardown follows this timeline:

| Phase | Expected Duration | Mechanism |
|---|---|---|
| Post-disconnect inactivity window | 5 min | `AutoscalingMetric/pumpkin-players` PromQL `max_over_time(...[5m])` |
| HPA stabilization and metric scrape latency | ~1 to 2 min | `HPA/pumpkin` `scaleDown.stabilizationWindowSeconds: 60` + 15s Prometheus scrape |
| Graceful pod termination and world save | ~10 to 30 sec (max 120 sec) | `StatefulSet/pumpkin` `terminationGracePeriodSeconds: 120` |
| Cloud Scheduler cleanup trigger wait | up to 5 min | Scheduled cleanup cron interval (`*/5 * * * *`) |
| GCP load balancer / forwarding rule release | ~30 to 60 sec | GKE service controller teardown after `Service/pumpkin-public` deletion |

Expected maximum cleanup delay from last player disconnect to full load balancer release: approximately 11 to 13 minutes (or roughly 5m idle + up to 5m scheduler interval + HPA/pod/LB teardown).

### Inspecting Cloud Scheduler and Cloud Run Logs for `orphan_warning`

Check scheduler job health and recent executions:

```bash
export PUMPKIN_PROJECT_ID="<pumpkin-project-id>"
export REGION="europe-west10"

gcloud scheduler jobs list \
  --project="${PUMPKIN_PROJECT_ID}" \
  --location="${REGION}"

gcloud logging read \
  'resource.type="cloud_scheduler_job" AND resource.labels.location="europe-west10"' \
  --project="${PUMPKIN_PROJECT_ID}" \
  --limit=30 \
  --format="table(timestamp,resource.labels.job_id,httpRequest.status,jsonPayload.status)"
```

Inspect `pumpkin-manager` Cloud Run logs for `orphan_warning`, cleanup failures, or startup timeouts:

```bash
gcloud logging read \
  'resource.type="cloud_run_revision" AND resource.labels.service_name="pumpkin-manager" AND (jsonPayload.event="orphan_warning" OR textPayload:"orphan_warning" OR severity>=WARNING)' \
  --project="${PUMPKIN_PROJECT_ID}" \
  --limit=50 \
  --format="table(timestamp,severity,jsonPayload.event,jsonPayload.message,textPayload)"
```

### Safe Manual Cleanup of Orphaned Resources

Always confirm that no player session is active or starting before deleting network resources:

1. Verify `StatefulSet/pumpkin` is scaled to `0` and no `pumpkin-0` pod exists:
   ```bash
   kubectl -n gcp-pumpkin get statefulset/pumpkin pods
   ```
   Do not continue if `READY` is non-zero, `REPLICAS` is `1`, or a `pumpkin-0` pod is `Pending`/`Running`.
2. Check for a leftover `Service/pumpkin-public` and delete it if present:
   ```bash
   kubectl -n gcp-pumpkin get svc pumpkin-public -o wide
   kubectl -n gcp-pumpkin delete svc pumpkin-public --ignore-not-found
   ```
3. Wait 60 seconds for the GKE service controller to deprovision GCP load balancer objects, then inspect regional Compute Engine resources:
   ```bash
   gcloud compute forwarding-rules list \
     --project="${PUMPKIN_PROJECT_ID}" \
     --regions="${REGION}"

   gcloud compute target-pools list \
     --project="${PUMPKIN_PROJECT_ID}" \
     --regions="${REGION}"

   gcloud compute backend-services list \
     --project="${PUMPKIN_PROJECT_ID}" \
     --filter="region:( ${REGION} )"

   gcloud compute addresses list \
     --project="${PUMPKIN_PROJECT_ID}" \
     --regions="${REGION}"

   gcloud compute firewall-rules list \
     --project="${PUMPKIN_PROJECT_ID}" \
     --filter="name~'^k8s-'"
   ```
4. Only if a forwarding rule remains after `Service/pumpkin-public` is gone, inspect its description first to confirm it belongs to `gcp-pumpkin/pumpkin-public`, then delete it:
   ```bash
   gcloud compute forwarding-rules describe "<FORWARDING_RULE_NAME>" \
     --project="${PUMPKIN_PROJECT_ID}" \
     --region="${REGION}" \
     --format="yaml(name,description,IPAddress,target,backendService)"

   gcloud compute forwarding-rules delete "<FORWARDING_RULE_NAME>" \
     --project="${PUMPKIN_PROJECT_ID}" \
     --region="${REGION}"
   ```
   If an associated GKE-created target pool, regional backend service, health check, or `k8s-fw-*` firewall rule for `gcp-pumpkin/pumpkin-public` was left behind, confirm its description matches `gcp-pumpkin/pumpkin-public` before deleting it.

## 5. Scale-to-Zero and End-to-End Verification Checklist

Execute this checklist during an operator-approved end-to-end validation run. Redact personal emails, tokens, and private player data before publishing recorded results.

### 5.1 Pre-Flight Zero-Replica Baseline

Confirm the cluster starts completely idle with zero game compute and zero external game networking:

```bash
export PUMPKIN_PROJECT_ID="<pumpkin-project-id>"
export REGION="europe-west10"
export API_BASE_URL="<cloud-run-api-url>"
export WEB_BUCKET="${PUMPKIN_PROJECT_ID}-web"
export MANAGER_K8S_USER="<cloud-run-runtime-sa-email>"

gcloud container clusters get-credentials gcp-pumpkin \
  --region="${REGION}" \
  --project="${PUMPKIN_PROJECT_ID}" \
  --dns-endpoint

kubectl -n gcp-pumpkin get statefulset,hpa,autoscalingmetric,pods,svc
gcloud compute forwarding-rules list --project="${PUMPKIN_PROJECT_ID}" --regions="${REGION}"
gcloud compute addresses list --project="${PUMPKIN_PROJECT_ID}" --regions="${REGION}"
```

Pass criteria:

- `StatefulSet/pumpkin` shows `0/0`.
- No `pumpkin-0` pod and no extra continuously running controller pods in `gcp-pumpkin`.
- No `Service/pumpkin-public`, no external forwarding rules, and no reserved external IP addresses.

### 5.2 Kubernetes RBAC Positive and Negative Checks

Verify the Cloud Run runtime identity has only the minimum namespace-scoped permissions:

```bash
# Positive checks (all must print: yes)
kubectl auth can-i get statefulsets/pumpkin -n gcp-pumpkin --as="${MANAGER_K8S_USER}"
kubectl auth can-i get statefulsets/scale --subresource=scale -n gcp-pumpkin --as="${MANAGER_K8S_USER}"
kubectl auth can-i patch statefulsets/scale --subresource=scale -n gcp-pumpkin --as="${MANAGER_K8S_USER}"
kubectl auth can-i get pods -n gcp-pumpkin --as="${MANAGER_K8S_USER}"
kubectl auth can-i list pods -n gcp-pumpkin --as="${MANAGER_K8S_USER}"
kubectl auth can-i get services/pumpkin-public -n gcp-pumpkin --as="${MANAGER_K8S_USER}"
kubectl auth can-i create services -n gcp-pumpkin --as="${MANAGER_K8S_USER}"
kubectl auth can-i delete services/pumpkin-public -n gcp-pumpkin --as="${MANAGER_K8S_USER}"

# Negative checks (all must print: no)
kubectl auth can-i get secrets -n gcp-pumpkin --as="${MANAGER_K8S_USER}"
kubectl auth can-i list secrets -n kube-system --as="${MANAGER_K8S_USER}"
kubectl auth can-i delete statefulsets/pumpkin -n gcp-pumpkin --as="${MANAGER_K8S_USER}"
kubectl auth can-i delete pvc/pumpkin-data -n gcp-pumpkin --as="${MANAGER_K8S_USER}"
kubectl auth can-i delete services/pumpkin -n gcp-pumpkin --as="${MANAGER_K8S_USER}"
kubectl auth can-i create deployments -n gcp-pumpkin --as="${MANAGER_K8S_USER}"
kubectl auth can-i list pods -n default --as="${MANAGER_K8S_USER}"
kubectl auth can-i list pods -n kube-system --as="${MANAGER_K8S_USER}"
```

### 5.3 Authorization, Polling Safety, and Concurrent Start Idempotency

1. Anonymous requests must return HTTP `401`:
   ```bash
   curl -i "${API_BASE_URL}/v1/status"
   curl -i -X POST "${API_BASE_URL}/v1/start"
   ```
2. Non-allowlisted or revoked Google account token must return HTTP `403` and trigger no cluster changes.
3. Player token calling the internal cleanup endpoint must return HTTP `403`.
4. Polling `GET /v1/status` while `offline` with an invited player token must return `state: "offline"` and must never scale `StatefulSet/pumpkin` above `0` or create `Service/pumpkin-public`.
5. Concurrent start test (two simultaneous authorized requests):
   ```bash
   curl -sS -X POST -H "Authorization: Bearer ${PLAYER_ID_TOKEN}" "${API_BASE_URL}/v1/start" > /tmp/start-a.json &
   curl -sS -X POST -H "Authorization: Bearer ${PLAYER_ID_TOKEN}" "${API_BASE_URL}/v1/start" > /tmp/start-b.json &
   wait
   cat /tmp/start-a.json; echo
   cat /tmp/start-b.json; echo
   rm -f /tmp/start-a.json /tmp/start-b.json
   ```
   Pass criteria: both responses return `200`/`202` with the same `sessionId`, `StatefulSet/pumpkin` scales to `1` replica (never > 1), and only one `Service/pumpkin-public` exists.

### 5.4 Cold Start from Zero, External Play, and World Persistence

1. Record start timestamp `T0` (UTC) from zero replicas (including when HPA previously scaled the workload to 0).
2. Open `https://storage.googleapis.com/<project_id>-web/index.html` on desktop and mobile, sign in as an invited player, and click Start Server.
3. Observe stage progression (`provisioning_pod` -> `awaiting_ip` -> `starting_minecraft` -> `ready`) and record `T_ready` when `state === "online"` and `<ip>:25565` appears.
4. Join `<ip>:25565` from an external network using an unmodified Minecraft: Java Edition client (no VPN, tunnel, or GCP credentials).
5. Stay connected for more than 5 minutes and verify `HPA/pumpkin` and `AutoscalingMetric/pumpkin-players` hold replicas at `1`:
   ```bash
   kubectl -n gcp-pumpkin describe autoscalingmetric pumpkin-players
   kubectl -n gcp-pumpkin describe hpa pumpkin
   ```
6. Make a recognizable world change (for example place a sign or distinctive block structure and record coordinates).
7. Disconnect for 2 to 3 minutes, then reconnect before 5 minutes have elapsed. Confirm the idle timer resets and the server stays online without shutting down.

### 5.5 Scale-to-Zero, Telemetry Safety, Never-Joined Expiry, and World Reload

1. Disconnect all players and record `T_disconnect` (UTC).
2. Watch `HPA/pumpkin` and `StatefulSet/pumpkin`:
   ```bash
   kubectl -n gcp-pumpkin get hpa,statefulset,pods,svc -w
   ```
   - Confirm `pumpkin-0` stays running for the 5-minute idle window, then terminates gracefully (check `kubectl -n gcp-pumpkin logs pumpkin-0 -c pumpkin` before termination completes to confirm clean world save).
   - Record `T_scaled_zero` when `StatefulSet/pumpkin` reaches `0/0`.
   - Confirm transient telemetry gaps or temporary GKE query errors do not prematurely delete `Service/pumpkin-public` while a session is active or in its startup grace period.
3. Wait for the scheduled Cloud Scheduler cleanup run and record `T_lb_deleted` when `Service/pumpkin-public` and its GCP forwarding rule are removed.
   - Verify the web UI clears the old `<ip>:25565` address immediately once `state !== "online"`.
   - Verify a second scheduled cleanup run succeeds idempotently with no changes or errors.
4. Test a never-joined session:
   - Start the server from the web UI and do not connect any Minecraft client.
   - Confirm the ~5-minute startup grace period expires cleanly, `StatefulSet/pumpkin` returns to `0`, and Cloud Scheduler removes `Service/pumpkin-public`.
5. Restart from the web UI and verify world persistence:
   - Click Start Server again, confirm the UI shows the new ephemeral `<ip>:25565` without showing any stale address from the previous session.
   - Join from Minecraft: Java Edition and verify the recognizable world change from Step 5.4 is intact.

### 5.6 Failed Startup and Recovery Test

1. Exercise a controlled startup failure (for example simulating a startup timeout or temporary unschedulable/unready pod in a maintenance window) and observe the API transition to `state: "failed"` (`stage: "startup_timeout"` or `"error"`).
2. Confirm the web UI:
   - Displays the `Failed` pill and diagnostic message.
   - Clears any displayed IP address.
   - Enables the Retry Start button.
3. Confirm Cloud Scheduler cleanup removes any temporary `Service/pumpkin-public`, `StatefulSet/pumpkin` returns to `0`, and zero orphaned forwarding rules or external IPs remain.
4. Revert the injected failure condition, click Retry Start in the web UI, and confirm the server recovers cleanly to `online`.

### 5.7 Measured Timings and Billing / Cost Observation Breakdown

Record actual timings and GCP Billing export / console metrics across at least one full active session plus a dedicated idle observation window (for example 24 to 72 hours with zero starts). Separate baseline infrastructure costs from incremental on-demand costs.

Timing summary template:

| Metric | Measured Value | Notes |
|---|---|---|
| Cold start (`T_ready - T0`) | | Includes GKE Autopilot ARM64 node + pod + LB IP + world load |
| Idle-to-zero (`T_scaled_zero - T_disconnect`) | | 5m idle window + HPA stabilization + graceful shutdown |
| Full network cleanup (`T_lb_deleted - T_disconnect`) | | Includes scheduler wait + GCP forwarding rule teardown |
| Billing observation interval | | Start date/time to end date/time (UTC) |

Cost breakdown template:

| Cost Category | Service / SKU | Scope | Measured Usage | Observed Cost | Free-Tier Assumption |
|---|---|---|---|---|---|
| Baseline (pre-existing) | Persistent Disk (`pumpkin-data` PVC) | Always present | | | None |
| Baseline (pre-existing) | GKE Autopilot cluster management / baseline | Always present | | | 1 free Autopilot/standard cluster management fee per billing account if applicable |
| Incremental (idle + active) | Cloud Run (`pumpkin-manager`) | Requests, vCPU-s, GiB-s | | | Monthly free tier: 2M requests, 180k vCPU-s, 360k GiB-s |
| Incremental (idle + active) | Cloud Scheduler | 1 cleanup job | | | 3 free jobs per billing account |
| Incremental (idle + active) | Cloud Storage (`<project_id>-web`) | Storage, Class B reads, egress | | | Regional storage / ops outside US free tier; verify actual SKU charge |
| Incremental (active only) | Compute Engine Networking (ephemeral NLB forwarding rule + egress) | Active session hours only | | | None; must be 0 during idle window |
| Incremental (active only) | GKE Autopilot ARM64 Pod Compute | `pumpkin-0` active runtime only | | | None; must be 0 during idle window |

Before declaring the idle cost target met:

- Confirm incremental idle networking (forwarding rules, external IPs) and game pod compute usage are zero during the idle observation window.
- Investigate any unexpected recurring incremental SKU charge before closing the verification issue.

## 6. Operator Troubleshooting Quick Reference

| Symptom | Likely Cause | Check and Fix |
|---|---|---|
| Page shows Configuration required banner | `./config.json` missing in `<project_id>-web` or still contains `REPLACE` placeholders | Upload populated `config.json` with `no-cache` headers per [web/pumpkin/README.md](../../web/pumpkin/README.md) |
| Browser blocks Google Sign-In button | Third-party script/iframe blocker or OAuth authorized JavaScript origin mismatch | Verify OAuth Web Client ID allows origin `https://storage.googleapis.com` and browser allows `accounts.google.com` |
| API returns `401` | Expired Google ID token or audience (`googleClientId`) mismatch | Sign in again; verify Cloud Run `PLAYER_OIDC_AUDIENCE` matches `config.json` `googleClientId` |
| API returns `403` | Missing or disabled Firestore `players/<lowercase-email>` document, or player called cleanup endpoint | Check Firestore `(default)` database for `players/<lowercase-email>` with boolean `enabled: true`; confirm lowercase email document ID |
| Browser CORS error calling Cloud Run | Cloud Run CORS allowed origin does not match `https://storage.googleapis.com` | Verify Cloud Run `ALLOWED_WEB_ORIGIN` equals `https://storage.googleapis.com` (no trailing slash or path) |
| Stuck in `provisioning_pod` | GKE Autopilot ARM64 (`arm64-axion`) capacity or image pull issue | Inspect `kubectl -n gcp-pumpkin describe pod pumpkin-0` and cluster events |
| Stuck in `awaiting_ip` | `Service/pumpkin-public` blocked by org policy or quota | Inspect `kubectl -n gcp-pumpkin describe svc pumpkin-public` and `compute.managed.restrictProtocolForwardingCreationForTypes` |
| `orphan_warning` in Cloud Run logs | `Service/pumpkin-public` or GCP forwarding rule did not release cleanly | Follow Section 4 safe manual cleanup after verifying `StatefulSet/pumpkin` is at `0` |
| World save `EPERM` on `level.dat` | Imported world files owned by wrong UID | Verify `seed-config` initContainer completed cleanly in `kubectl -n gcp-pumpkin logs pumpkin-0 -c seed-config` |
