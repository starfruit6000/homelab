# Platform CI/CD (Cloud Build Strict Plan → Approval → Apply)

This module sets up a **100% GCP-native, keyless OpenTofu deployment pipeline** in `common/platform-cicd-*` for:
- `opentofu/gcp/production/gcp-pumpkin` (`production/` folder, `tofu-apply-prod` SA)
- `opentofu/gcp` (`common/` + Org governance, `tofu-apply-org` SA)

## How It Works

1. **PR opened:** `tofu-plan-<env>-pr` runs `cloudbuild/opentofu-plan.yaml` as read-only `tofu-plan` SA (no apply queued).
2. **Merged to `main`:** `tofu-plan-<env>` runs `tofu plan -detailed-exitcode -lock=false -out=tfplan`:
   - Exit `0` (no changes) → stops cleanly.
   - Exit `2` (changes found) → uploads `tfplan` + `plan.txt` to the write-once `*-tfplans` GCS bucket (`objectCreator` only) and invokes `tofu-apply-<env>` at the exact `COMMIT_SHA` with `_PLAN_SHA256`.
3. **Approval gate:** `tofu-apply-<env>` enters `PENDING` and publishes an event to the `cloud-builds` Pub/Sub topic (`cloud-builds-pending-approvals` subscription). Only `xmaciejmichalek@gmail.com` holds `roles/cloudbuild.approver` (while `gorgonzola5000@michalek.sh` / `agy` MCP can only view logs).
4. **Strict immutable apply:** After approval, `tofu-apply-<env>` downloads `tfplan`, verifies `sha256sum -c` against `_PLAN_SHA256`, and runs `tofu apply tfplan`.

## Bootstrap Steps

1. **Create the read-only Google Account** `gorgonzola5000@michalek.sh` at `https://accounts.google.com/signup` → **"Use your existing email"** (must exist as a Google Account before `tofu apply` binds IAM roles to it).
2. **Apply `opentofu/gcp`** as `xmaciejmichalek@gmail.com` to create folders, `platform-iam-*`, `platform-cicd-*`, and the 3 deployer SAs:
   ```sh
   cd opentofu/gcp
   tofu plan
   tofu apply
   tofu output platform_cicd_project_id
   tofu output platform_iam_project_id
   tofu output state_bucket_prefixes
   ```
3. **Authorize the Cloud Build GitHub App once** in Cloud Console (`Cloud Build → Repositories (2nd gen) → Connect host`) inside `platform-cicd-*` to obtain `github_app_installation_id` and `github_oauth_token_secret_version`.
4. **Apply `opentofu/gcp/common/platform-cicd`:**
   ```sh
   cd common/platform-cicd
   tofu init -var="project_id=<platform-cicd-project-id>"
   tofu apply \
     -var="project_id=<platform-cicd-project-id>" \
     -var="github_app_installation_id=<installation-id>" \
     -var="github_oauth_token_secret_version=<secret-version-name>" \
     -var="pumpkin_project_id=<gcp-pumpkin-project-id>"
   ```
5. **Optional phone notifier:** Attach a Cloud Run push endpoint (e.g., forwarding to `ntfy`, Pushover, or Telegram) to `google_pubsub_subscription.pending_approvals` whenever you choose your notification app.
