# GCP Landing Zone

OpenTofu landing zone for Google Cloud modeled after Google's [`terraform-example-foundation`](https://github.com/terraform-google-modules/terraform-example-foundation), with five projects under the five-project billing quota.

## Organization & Stage Layout

```text
organizations/388691868909
├── common/
│   └── state-986ecc0fd7e6ac68          # OpenTofu GCS state, quota project, tfplans, Cloud Build SAs & Pub/Sub
├── development/
│   └── homelab-dev-<hex>               # Local RKE2 Velero backups
├── testing/
└── production/
    ├── net-prod-<hex>                  # Shared VPC host (vpc-prod, dual-stack gke-eu-west3 subnet)
    ├── homelab-prod-<hex>              # Production RKE2 Velero backups
    └── gcp-pumpkin-<hex>               # Shared VPC service project (GKE Autopilot cluster & GCS storage)
```

| Stage | Path | GCS State Prefix (`state-fb107052ecea5c81`) | Owns |
|---|---|---|---|
| 0 | `0-bootstrap/` | `state-fb107052ecea5c81` | Admin org/billing/xpnAdmin IAM, `common/` folder, `state` seed project, state & `tfplans` buckets, deployer SAs, `cloud-builds` PENDING Pub/Sub |
| 1 | `1-org/envs/shared/` | `1-org` | Baseline & EU data residency (`in:eu-locations`) Org Policies, org monthly budget (150 PLN), org-level read-only IAM |
| 2 | `2-environments/envs/{development,testing,production}/` | `2-environments/<env>` | Environment folders and folder-level IAM via `2-environments/modules/env_baseline` |
| 3 | `3-networks-svpc/envs/{development,testing,production}/` | `3-networks-svpc/<env>` | Shared VPC host projects & subnets (`production`: `net-prod`, `vpc-prod`, `gke-eu-west3`; `development`/`testing`: placeholders) |
| 4 | `4-projects/envs/{development,testing,production}/` | `4-projects/<env>` | Homelab backup projects in development and production, plus Pumpkin, its Shared VPC attachment, host IAM and budget in production |
| 5 | `5-app-infra/envs/{development,testing,production}/` | `5-app-infra/<env>` | [Velero buckets and federation](5-app-infra/modules/velero-gcs/README.md) in development and production, plus Pumpkin GKE, registry caches, storage, secrets and Workload Identity in production |

## Identities

| Principal | Role / Scope |
|---|---|
| `xmaciejmichalek@gmail.com` | Break-glass org/billing admin and Cloud Build `PENDING` approver |
| `gorgonzola5000x@gmail.com` | Daily read-only & MCP user (`CLOUDSDK_BILLING_QUOTA_PROJECT=state-986ecc0fd7e6ac68`) |
| `tofu-plan@state-986ecc0fd7e6ac68.iam.gserviceaccount.com` | Reads state, creates plan objects, and can submit builds through `roles/cloudbuild.builds.editor` |
| `tofu-apply-org@state-986ecc0fd7e6ac68.iam.gserviceaccount.com` | Deployment account for stages `1-org` through `4-projects` |
| `tofu-apply-prod@state-986ecc0fd7e6ac68.iam.gserviceaccount.com` | Deployment account for `production/` and `5-app-infra/production/` state |

The [plan](../../cloudbuild/opentofu-plan.yaml) and [apply](../../cloudbuild/opentofu-apply.yaml) build definitions depend on separately configured Cloud Build triggers. The apply trigger must require approval. The OpenTofu stacks here do not create the triggers.

## Validate a change

Each of the 14 roots has its own GCS state prefix and committed provider lock file. The organization root is `1-org/envs/shared`. The directory `2-environments/modules/env_baseline` is a shared module, so validate all three environment roots when it changes.

From a fresh checkout, run these checks from the repository root. They leave the backend disabled and reuse the locked provider versions.

```bash
(
  set -e
  cd opentofu/gcp
  tofu fmt -check -recursive
  for root in 0-bootstrap 1-org/envs/shared \
    {2-environments,3-networks-svpc,4-projects,5-app-infra}/envs/{development,testing,production}
  do
    echo "$root"
    tofu -chdir="$root" init -backend=false -input=false -lockfile=readonly
    tofu -chdir="$root" validate
  done
)
```

## Check deployed infrastructure

In an authorized operator checkout, check the roots in stage order from bootstrap through application infrastructure. For example, from `opentofu/gcp` run the following for the production project.

```sh
tofu -chdir=4-projects/envs/production init -input=false -lockfile=readonly
tofu -chdir=4-projects/envs/production plan -input=false -detailed-exitcode
```

Exit code 0 means no changes, 1 indicates an error, and 2 means the plan proposes changes. Review each plan before proceeding. The [PumpkinMC runbook](../../kubernetes/fleet/clusters/gcp-pumpkin/README.md) covers the separate Kubernetes deployment.
