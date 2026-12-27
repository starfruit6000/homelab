# Homelab

## Runbooks

- [Deployment order](docs/deployment-order.md): end-to-end rollout sequence (GCP, local VMs, local WIF, bare metal, production WIF)
- [Installation](docs/installation.md): ZFS `tank` pool and keyfile setup for bare-metal hosts and local VMs
- [Cluster bootstrap](docs/cluster-bootstrap.md): running `bootstrap-flux`, fetching kubeconfigs, and verifying CSI snapshots
- [Velero WIF](docs/velero-wif.md): enrolling local or bare-metal clusters in GCP Workload Identity Federation
- [Velero backup testing](docs/velero-testing.md): verifying Velero GCS backups across primary and standby clusters
- [Google Cloud](opentofu/gcp/README.md): OpenTofu stages, state prefixes, and setup scripts
