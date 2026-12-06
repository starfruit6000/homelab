# GCP Landing Zone (Staged OpenTofu Foundation)

Modeled after Google's [`terraform-example-foundation`](https://github.com/terraform-google-modules/terraform-example-foundation) so each stage has a small, reviewable plan, its own GCS state prefix, and zero IAM propagation races across stages.

## Stages (Apply in Order)

```text
opentofu/gcp/
├── 0-bootstrap/                         # State: state-fb107052ecea5c81
│                                        # Admin org/billing IAM, common/ folder, state, platform-iam, platform-cicd, CI/CD SAs
├── 1-org/                               # State: 1-org
│                                        # development/testing/production folders, Org Policies, org budget, folder IAM
├── 2-cicd/                              # State: <platform-cicd-project-id>
│                                        # Cloud Build v2 GitHub triggers, write-once tfplans bucket, PENDING Pub/Sub
└── 3-projects/
    ├── project-factory/                 # State: 3-projects
    │                                    # Adopts gcp-lab & gcp-lab-pl into development/, creates gcp-pumpkin in production/ + budget
    ├── development/gcp-lab-pl/          # Existing lab GKE cluster (until deleted)
    ├── testing/
    └── production/gcp-pumpkin/          # PumpkinMC GKE Autopilot ARM64 + backups + GCS world import
```

## Rollout Runbook (Cloud Shell)

> **Prerequisites:**
> 1. Register `gorgonzola5000@michalek.sh` as a Google Account (`https://accounts.google.com/signup` → "Use your existing email").
> 2. Enable APIs on `state-986ecc0fd7e6ac68`: `gcloud services enable billingbudgets.googleapis.com orgpolicy.googleapis.com --project=state-986ecc0fd7e6ac68`.

```sh
# Stage 0: Bootstrap (releases old org policies & projects without destroying them)
cd opentofu/gcp/0-bootstrap
tofu init
tofu plan   # verify 0 destroys (only "will no longer be managed" for migrated resources)
tofu apply

# Stage 1: Org folders, Org Policies (imports existing 3), org budget, folder IAM
cd ../1-org
tofu init
tofu plan   # verify 3 imports, 0 destroys
tofu apply

# Stage 3a: Project Factory (imports gcp-lab & gcp-lab-pl into development/, creates gcp-pumpkin)
cd ../3-projects/project-factory
tofu init
tofu plan   # verify 2 imports moved in-place to development/, gcp-pumpkin created in production/
tofu apply
PUMPKIN_PROJECT_ID="$(tofu output -json project_ids | jq -r '."gcp-pumpkin"')"

# Stage 3b: Deploy PumpkinMC GKE Autopilot infrastructure
cd ../production/gcp-pumpkin
tofu init -var="project_id=${PUMPKIN_PROJECT_ID}"
tofu apply -var="project_id=${PUMPKIN_PROJECT_ID}" -var="world_source_bucket=<your-gcs-bucket>"

# Stage 2: Wire Cloud Build strict Plan -> Approval -> Apply triggers (after connecting GitHub App in platform-cicd)
cd ../../2-cicd
# See 2-cicd/README.md for GitHub App connection inputs
```
