# GCP Landing Zone

OpenTofu landing zone for Google Cloud modeled after Google's [`terraform-example-foundation`](https://github.com/terraform-google-modules/terraform-example-foundation), sized to a **3-project** platform/production footprint (`state` + `net-prod` + `gcp-pumpkin`) to fit a 5-project billing quota.

## Organization & Stage Layout

```text
organizations/388691868909
├── common/
│   └── state-986ecc0fd7e6ac68          # OpenTofu GCS state, quota project, tfplans, Cloud Build SAs & Pub/Sub
├── development/
│   ├── gcp-lab-fa5b17f750b4da0a        # Legacy lab project
│   └── gcp-lab-pl-fed059c83c5b8ef0     # Legacy Poland GKE lab project
├── testing/
└── production/
    ├── net-prod-<hex>                  # Shared VPC host (vpc-prod, dual-stack gke-eu-west3 subnet)
    └── gcp-pumpkin-<hex>               # Shared VPC service project (private GKE Autopilot cluster & GCS storage)
```

| Stage | Path | GCS State Prefix (`state-fb107052ecea5c81`) | Owns |
|---|---|---|---|
| 0 | `0-bootstrap/` | `state-fb107052ecea5c81` | Admin org/billing/xpnAdmin IAM, `common/` folder, `state` seed project, state & `tfplans` buckets, deployer SAs, `cloud-builds` PENDING Pub/Sub |
| 1 | `1-org/envs/shared/` | `1-org` | Baseline & EU data residency (`in:eu-locations`) Org Policies, org monthly budget (150 PLN), org-level read-only IAM |
| 2 | `2-environments/envs/{development,testing,production}/` | `2-environments/<env>` | Environment folders and folder-level IAM via `2-environments/modules/env_baseline` |
| 3 | `3-networks-svpc/envs/{development,testing,production}/` | `3-networks-svpc/<env>` | Shared VPC host projects & subnets (`production`: `net-prod`, `vpc-prod`, `gke-eu-west3`; `development`/`testing`: placeholders) |
| 4 | `4-projects/envs/{development,testing,production}/` | `4-projects/<env>` | Project factory: service projects, Shared VPC attachments, GKE Service Agent host IAM, project budgets (`testing`: placeholder) |
| 5 | `5-app-infra/envs/{development,testing,production}/` | `5-app-infra/<env>` | Platform/workload infrastructure (`production`: private GKE Autopilot cluster, managed GCS bucket, Workload Identity; `development`/`testing`: placeholders) |

## Identities

| Principal | Role / Scope |
|---|---|
| `xmaciejmichalek@gmail.com` | Break-glass org/billing admin and Cloud Build `PENDING` approver |
| `gorgonzola5000x@gmail.com` | Daily read-only & MCP user (`CLOUDSDK_BILLING_QUOTA_PROJECT=state-986ecc0fd7e6ac68`) |
| `tofu-plan@state-986ecc0fd7e6ac68.iam.gserviceaccount.com` | Read-only plan SA (write-once `tfplans` bucket) |
| `tofu-apply-org@state-986ecc0fd7e6ac68.iam.gserviceaccount.com` | Approval-gated apply SA for stages `1-org` through `4-projects` |
| `tofu-apply-prod@state-986ecc0fd7e6ac68.iam.gserviceaccount.com` | Approval-gated apply SA scoped to `production/` and `5-app-infra/production/` state |

## Apply Order

Run all stages from `opentofu/gcp/` using `tofu -chdir=...`:

```sh
cd opentofu/gcp

# 0. Bootstrap
tofu -chdir=0-bootstrap init && tofu -chdir=0-bootstrap apply

# 1. Organization
tofu -chdir=1-org/envs/shared init && tofu -chdir=1-org/envs/shared apply

# 2–5. Per-environment stages
for stage in 2-environments 3-networks-svpc 4-projects 5-app-infra; do
  for env in development testing production; do
    tofu -chdir="${stage}/envs/${env}" init
    tofu -chdir="${stage}/envs/${env}" apply
  done
done
```
