# GCP Landing Zone

OpenTofu landing zone for Google Cloud modeled after Google's [`terraform-example-foundation`](https://github.com/terraform-google-modules/terraform-example-foundation), sized to a **3-project** platform/production footprint (`state` + `net-prod` + `gcp-pumpkin`) to fit a 5-project billing quota.

## Organization & Directory Layout

```text
organizations/388691868909
├── common/
│   └── state-986ecc0fd7e6ac68          # OpenTofu GCS state, quota project, Cloud Build CI/CD, deployer SAs
├── development/
│   ├── gcp-lab-fa5b17f750b4da0a        # Legacy lab project
│   └── gcp-lab-pl-fed059c83c5b8ef0     # Legacy Poland GKE lab project
├── testing/
└── production/
    ├── net-prod-<hex>                  # Shared VPC host (vpc-prod, dual-stack gke-eu-west3 subnet, Cloud NAT)
    └── gcp-pumpkin-<hex>               # Shared VPC service project (GKE Autopilot ARM64 for PumpkinMC)
```

| Stage | Path | GCS State Prefix (`state-fb107052ecea5c81`) | Owns |
|---|---|---|---|
| 0 | `0-bootstrap/` | `state-fb107052ecea5c81` | Admin org/billing/xpnAdmin IAM, `common/` folder, `state` seed/CI/CD project, state & `tfplans` buckets, deployer SAs, `cloud-builds` PENDING Pub/Sub, optional GitHub v2 triggers (`cb.tf`) |
| 1 | `1-org/envs/shared/` | `1-org` | Baseline & EU data residency (`in:eu-locations`) Org Policies, org monthly budget (150 PLN), org-level read-only IAM |
| 2 | `2-environments/envs/{development,testing,production}/` | `2-environments/<env>` | Environment folders and folder-level IAM via `2-environments/modules/env_baseline` |
| 3 | `3-networks-svpc/envs/production/` | `3-networks-svpc/production` | `net-prod` Shared VPC host project, `vpc-prod`, dual-stack `gke-eu-west3` subnet (`pods`/`services` secondary ranges), Cloud Router & Cloud NAT |
| 4 | `4-projects/envs/{development,production}/` | `4-projects/<env>` | Project factory: project creation, Shared VPC service attachment, GKE Service Agent host IAM, per-project billing budgets |
| 5 | `5-app-infra/envs/{development,testing,production}/` | `<project-id>` | Workload infrastructure (e.g., `production/gcp-pumpkin/` GKE Autopilot cluster, static IP, backups, Workload Identity) |

## Identities & CI/CD

| Principal | Role / Scope |
|---|---|
| `xmaciejmichalek@gmail.com` | Break-glass org/billing admin and Cloud Build `PENDING` approver |
| `gorgonzola5000x@gmail.com` | Daily read-only & MCP user (`CLOUDSDK_BILLING_QUOTA_PROJECT=state-986ecc0fd7e6ac68`) |
| `tofu-plan@state-986ecc0fd7e6ac68.iam.gserviceaccount.com` | Read-only Cloud Build plan SA (writes immutable `tfplan` to write-once `tfplans` bucket) |
| `tofu-apply-org@state-986ecc0fd7e6ac68.iam.gserviceaccount.com` | Approval-gated apply SA for stages `1-org`, `2-environments`, `3-networks-svpc`, `4-projects` |
| `tofu-apply-prod@state-986ecc0fd7e6ac68.iam.gserviceaccount.com` | Approval-gated apply SA scoped to `production/` and `gcp-pumpkin-*` state |

Pipeline definitions live in [`cloudbuild/opentofu-plan.yaml`](../../cloudbuild/opentofu-plan.yaml) and [`cloudbuild/opentofu-apply.yaml`](../../cloudbuild/opentofu-apply.yaml).

## Apply Order

Run all stages from `opentofu/gcp/` using `tofu -chdir=...`:

```sh
cd opentofu/gcp

# 0. Bootstrap (seed/CI/CD project, state bucket, SAs, tfplans, Pub/Sub)
tofu -chdir=0-bootstrap init && tofu -chdir=0-bootstrap apply

# 1. Organization policies, org budget, org-level read-only IAM
tofu -chdir=1-org/envs/shared init && tofu -chdir=1-org/envs/shared apply

# 2. Environment folders & baseline IAM
for env in development testing production; do
  tofu -chdir="2-environments/envs/${env}" init
  tofu -chdir="2-environments/envs/${env}" apply
done

# 3. Production Shared VPC host, subnet, and Cloud NAT
tofu -chdir=3-networks-svpc/envs/production init && tofu -chdir=3-networks-svpc/envs/production apply

# 4. Projects (development + production Shared VPC attachment)
tofu -chdir=4-projects/envs/development init && tofu -chdir=4-projects/envs/development apply
tofu -chdir=4-projects/envs/production init && tofu -chdir=4-projects/envs/production apply
PUMPKIN_PROJECT_ID="$(tofu -chdir=4-projects/envs/production output -json project_ids | jq -r '."gcp-pumpkin"')"

# 5. Workload infrastructure (PumpkinMC GKE Autopilot on Shared VPC)
tofu -chdir=5-app-infra/envs/production/gcp-pumpkin init -var="project_id=${PUMPKIN_PROJECT_ID}"
tofu -chdir=5-app-infra/envs/production/gcp-pumpkin apply \
  -var="project_id=${PUMPKIN_PROJECT_ID}" \
  -var="world_source_bucket=<your-gcs-bucket>"
```

### Optional: Enable Cloud Build v2 GitHub Triggers

Once the Cloud Build GitHub App is installed and its OAuth token is stored in Secret Manager in `state-986ecc0fd7e6ac68`:

```sh
tofu -chdir=0-bootstrap apply \
  -var="enable_cloudbuild_triggers=true" \
  -var="github_app_installation_id=<installation-id>" \
  -var="github_oauth_token_secret_version=<secret-version-name>" \
  -var="pumpkin_project_id=${PUMPKIN_PROJECT_ID}"
```
