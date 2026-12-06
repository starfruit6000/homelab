# GCP Landing Zone (`terraform-example-foundation` Layout)

Mirrors Google's [`terraform-example-foundation`](https://github.com/terraform-google-modules/terraform-example-foundation) stage numbering, `envs/<env>/` per-environment state isolation, and `2-environments/modules/env_baseline` module structure—sized for a homelab billing quota.

## Directory & State Structure

```text
opentofu/gcp/
├── 0-bootstrap/                                # State: state-fb107052ecea5c81
│   ├── main.tf                                 # Admin org/billing/xpnAdmin IAM, common/ folder, single seed/CI/CD project (`state`), SAs
│   └── cb.tf                                   # tfplans bucket, PENDING Pub/Sub, opt-in Cloud Build v2 GitHub triggers (hosted in `state`)
├── 1-org/
│   └── envs/shared/                            # State: 1-org
│                                               # Org Policies, org monthly budget, org-level read-only IAM
├── 2-environments/
│   ├── modules/env_baseline/                   # Reusable environment folder + IAM module
│   └── envs/
│       ├── development/                        # State: 2-environments/development
│       ├── testing/                            # State: 2-environments/testing
│       └── production/                         # State: 2-environments/production
├── 3-networks-svpc/
│   └── envs/production/                        # State: 3-networks-svpc/production (net-prod Shared VPC host + GKE subnet + Cloud NAT)
├── 4-projects/
│   └── envs/
│       ├── development/                        # State: 4-projects/development (imports gcp-lab & gcp-lab-pl into development/)
│       └── production/                         # State: 4-projects/production (creates gcp-pumpkin, attaches Shared VPC + GKE IAM + budget)
└── 5-app-infra/
    └── envs/
        ├── development/gcp-lab-pl/             # Existing lab GKE cluster (until deleted)
        ├── testing/
        └── production/gcp-pumpkin/             # PumpkinMC GKE Autopilot ARM64 on Shared VPC + static IP + backups + world import
```

## Rollout Runbook (Cloud Shell)

```sh
# 0. Refresh 0-bootstrap (adds compute.xpnAdmin, tfplans bucket, cloud-builds PENDING Pub/Sub)
cd opentofu/gcp/0-bootstrap && tofu apply

# 1. Refresh 1-org/envs/shared (imports 3 Secure-by-Default policies; forgets env folders without destroying them)
cd ../1-org/envs/shared && tofu init && tofu apply

# 2. Adopt the 3 environment folders into 2-environments (each is a tiny, independent state)
cd ../../../2-environments/envs/development && tofu init && tofu apply
cd ../testing && tofu init && tofu apply
cd ../production && tofu init && tofu apply

# 4a. Adopt existing dev projects into development/ (uses 0 new billing slots)
cd ../../../4-projects/envs/development && tofu init && tofu apply

# --- Below adds 2 new billed projects (net-prod & gcp-pumpkin): ensure billing quota or delete gcp-lab-pl first ---

# 3. Create production Shared VPC host (net-prod) + vpc-prod + gke-eu-west3 subnet + Cloud NAT
cd ../../../3-networks-svpc/envs/production && tofu init && tofu apply

# 4b. Create gcp-pumpkin in production/, attach to net-prod Shared VPC + GKE IAM + budget
cd ../../../4-projects/envs/production && tofu init && tofu apply
PUMPKIN_PROJECT_ID="$(tofu output -json project_ids | jq -r '."gcp-pumpkin"')"

# 5. Deploy PumpkinMC GKE Autopilot on Shared VPC
cd ../../../5-app-infra/envs/production/gcp-pumpkin
tofu init -var="project_id=${PUMPKIN_PROJECT_ID}"
tofu apply -var="project_id=${PUMPKIN_PROJECT_ID}" -var="world_source_bucket=<your-gcs-bucket>"

# 6. Optional: Enable Cloud Build v2 GitHub triggers in 0-bootstrap/cb.tf once GitHub App is connected in state:
cd ../../../../0-bootstrap
tofu apply \
  -var="enable_cloudbuild_triggers=true" \
  -var="github_app_installation_id=<installation-id>" \
  -var="github_oauth_token_secret_version=<secret-version-name>" \
  -var="pumpkin_project_id=${PUMPKIN_PROJECT_ID}"
```
