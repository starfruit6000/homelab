# GCP Landing Zone (Aligned with `terraform-example-foundation`)

Modeled after Google's [`terraform-example-foundation`](https://github.com/terraform-google-modules/terraform-example-foundation) with a Shared VPC (`3-networks`), Project Factory (`4-projects`), and App Infrastructure (`5-app-infra`).

## Stages (Apply in Order)

```text
opentofu/gcp/
├── 0-bootstrap/                         # State: state-fb107052ecea5c81
│                                        # Admin org/billing/xpnAdmin IAM, common/ folder, state, platform-cicd, CI/CD SAs
├── 1-org/                               # State: 1-org
│                                        # development/testing/production folders, Org Policies, org budget, folder IAM
├── 2-cicd/                              # State: <platform-cicd-project-id>
│                                        # Cloud Build v2 GitHub triggers (1-org, 3-networks, 4-projects, 5-app-infra)
├── 3-networks/                          # State: 3-networks (Shared VPC Host)
│                                        # net-prod host project in production/, vpc-prod, gke-eu-west3 dual-stack subnet, Cloud NAT
├── 4-projects/                          # State: 4-projects (Project Factory)
│                                        # Adopts gcp-lab & gcp-lab-pl into development/, creates gcp-pumpkin in production/,
│                                        # attaches gcp-pumpkin to Shared VPC + GKE Service Agent IAM + pumpkin budget
└── 5-app-infra/                         # Workload infrastructure inside service projects
    ├── development/gcp-lab-pl/          # Existing lab GKE cluster (until deleted)
    ├── testing/
    └── production/gcp-pumpkin/          # PumpkinMC GKE Autopilot ARM64 on Shared VPC + static IP + backups + GCS world import
```

## Rollout Runbook (Cloud Shell)

> **Billing quota note:** `3-networks` (`net-prod`) and `4-projects` (`gcp-pumpkin`) each add a billed project. Request a free billing quota bump at `https://support.google.com/code/contact/billing_quota_increase` (or delete `gcp-lab-pl` first) if you hit the default linked-project limit.

```sh
# 1. Refresh Stage 0 (adds compute.xpnAdmin + 3-networks/4-projects state prefix condition)
cd opentofu/gcp/0-bootstrap
tofu apply

# 2. Refresh Stage 1 (adds Shared VPC networkAdmin roles for tofu-apply-org)
cd ../1-org
tofu apply

# 3. Stage 3: Shared VPC Host Project (net-prod) + VPC + GKE subnet + Cloud NAT
cd ../3-networks
tofu init
tofu plan
tofu apply

# 4. Stage 4: Project Factory (imports gcp-lab & gcp-lab-pl, creates gcp-pumpkin, attaches Shared VPC + GKE IAM)
cd ../4-projects
tofu init
tofu plan
tofu apply
PUMPKIN_PROJECT_ID="$(tofu output -json project_ids | jq -r '."gcp-pumpkin"')"

# 5. Stage 5: Deploy PumpkinMC GKE Autopilot on Shared VPC
cd ../5-app-infra/production/gcp-pumpkin
tofu init -var="project_id=${PUMPKIN_PROJECT_ID}"
tofu apply -var="project_id=${PUMPKIN_PROJECT_ID}" -var="world_source_bucket=<your-gcs-bucket>"

# 6. Stage 2: Wire Cloud Build strict Plan -> Approval -> Apply triggers (see 2-cicd/README.md)
```
