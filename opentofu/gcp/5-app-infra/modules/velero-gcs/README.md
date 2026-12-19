# Velero backup buckets

Each cluster pair shares a private GCS bucket in Berlin for Kubernetes resources
and CSI snapshot metadata. Volume data stays on ZFS. The primary schedules
backups and the standby reads them from the same bucket and prefix.

| Cluster configuration | ReadWrite | ReadOnly |
| --- | --- | --- |
| [Development](../../envs/development/velero-clusters.json) | `meddle-local` | `animals-local` |
| [Production](../../envs/production/velero-clusters.json) | `meddle` | `animals` |

## Connect a cluster

Apply stage 4, then stage 5 with empty cluster maps (`{}`) before provisioning RKE2.
Once each cluster is running, print its public identity from the repository root.

```bash
(
  set -euo pipefail
  cluster=meddle-local  # Change for each cluster
  export KUBECONFIG="sops/$cluster/kube_config"
  issuer=$(kubectl get --raw /.well-known/openid-configuration | jq -er .issuer)
  jwks=$(kubectl get --raw /openid/v1/jwks)
  jq -n --arg name "$cluster" --arg issuer "$issuer" --argjson jwks "$jwks" \
    '{($name): {issuer_uri: $issuer, jwks: $jwks}}'
)
```

1. Review and merge the entry into the linked `velero-clusters.json`. Commit it and reapply only that environment's stage 5. Repeat when signing keys change.
2. Use the stage 5 output `velero_identities[cluster]`. Run Velero as `velero-server` in namespace `velero`. Project its token with `token_audience` at `/var/run/service-account/token`.
3. Mount `credential_config` as JSON and point `GOOGLE_APPLICATION_CREDENTIALS` to that file. Configure the GCP backup location with `velero_bucket`, `service_account` and `access_mode`.
