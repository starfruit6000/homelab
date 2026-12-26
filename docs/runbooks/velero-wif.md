# Velero Workload Identity Federation

Enroll a primary/standby cluster pair in GCP Workload Identity Federation so Velero can authenticate to its GCS backup bucket.

| Target | Stack | Primary | Standby |
|---|---|---|---|
| Local VMs | `velero-dev` | `meddle-local` | `animals-local` |
| Bare metal | `velero-prod` | `meddle` | `animals` |

## 1. Export OIDC issuer and JWKS

Run in `nix develop`. Set `STACK`, `PRIMARY`, `STANDBY`, `PRIMARY_KUBECONFIG`, and `STANDBY_KUBECONFIG` for the target pair:

```bash
# Local VMs
STACK=velero-dev
PRIMARY=meddle-local
STANDBY=animals-local
PRIMARY_KUBECONFIG=.vm-state/meddle-local.yaml
STANDBY_KUBECONFIG=.vm-state/animals-local.yaml

# Bare metal
# STACK=velero-prod
# PRIMARY=meddle
# STANDBY=animals
# PRIMARY_KUBECONFIG=.kube/meddle.yaml
# STANDBY_KUBECONFIG=.kube/animals.yaml
```

Write `clusters.json`:

```bash
jq -n \
  --arg primary "$PRIMARY" \
  --arg standby "$STANDBY" \
  --arg primary_issuer "$(KUBECONFIG="$PRIMARY_KUBECONFIG" kubectl get --raw /.well-known/openid-configuration | jq -r .issuer)" \
  --argjson primary_jwks "$(KUBECONFIG="$PRIMARY_KUBECONFIG" kubectl get --raw /openid/v1/jwks)" \
  --arg standby_issuer "$(KUBECONFIG="$STANDBY_KUBECONFIG" kubectl get --raw /.well-known/openid-configuration | jq -r .issuer)" \
  --argjson standby_jwks "$(KUBECONFIG="$STANDBY_KUBECONFIG" kubectl get --raw /openid/v1/jwks)" \
  '{
    ($primary): {issuer_uri: $primary_issuer, jwks: $primary_jwks},
    ($standby): {issuer_uri: $standby_issuer, jwks: $standby_jwks}
  }' > "opentofu/gcp/4-app-infra/${STACK}/clusters.json"
```

## 2. Apply OpenTofu

Commit and merge `opentofu/gcp/4-app-infra/${STACK}/clusters.json` and approve the Cloud Build apply for `4-app-infra/${STACK}` (or run `tofu apply` in `opentofu/gcp/4-app-infra/${STACK}`).

After apply completes, verify backups using [velero-testing.md](velero-testing.md).
