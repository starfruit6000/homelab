# Stage 2: Platform CI/CD (Cloud Build Strict Plan → Approval → Apply)

This module sets up a **100% GCP-native, keyless OpenTofu deployment pipeline** in `common/platform-cicd-*` for:
- `opentofu/gcp/1-org` (`tofu-apply-org` SA)
- `opentofu/gcp/3-networks` (`tofu-apply-org` SA)
- `opentofu/gcp/4-projects` (`tofu-apply-org` SA)
- `opentofu/gcp/5-app-infra/production/gcp-pumpkin` (`tofu-apply-prod` SA)

*(Stage `0-bootstrap` remains human-applied by design, matching `terraform-example-foundation`.)*

## Bootstrap Steps

1. Apply `0-bootstrap`, `1-org`, `3-networks`, and `4-projects` first (see [opentofu/gcp/README.md](../README.md)).
2. Authorize the Cloud Build GitHub App once in Cloud Console (`Cloud Build → Repositories (2nd gen) → Connect host`) inside `platform-cicd-*` to obtain `github_app_installation_id` and `github_oauth_token_secret_version`.
3. Apply `opentofu/gcp/2-cicd`:
   ```sh
   cd opentofu/gcp/2-cicd
   tofu init -var="project_id=<platform-cicd-project-id>"
   tofu apply \
     -var="project_id=<platform-cicd-project-id>" \
     -var="github_app_installation_id=<installation-id>" \
     -var="github_oauth_token_secret_version=<secret-version-name>" \
     -var="pumpkin_project_id=<gcp-pumpkin-project-id>"
   ```
4. **Optional phone notifier:** Attach a Cloud Run push endpoint (e.g., forwarding to `ntfy`, Pushover, or Telegram) to `google_pubsub_subscription.pending_approvals` whenever you choose your notification app.
