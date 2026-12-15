# Homelab

## Runbooks

- [Deployment order](docs/runbooks/deployment-order.md): end-to-end rollout sequence (GCP, local VMs, local WIF, bare metal, production WIF)
- [Installation](docs/runbooks/installation.md): Clevis/Tang enrollment on bare metal and ZFS `tank` pool and keyfile setup for bare-metal hosts and local VMs
- [Cluster bootstrap](docs/runbooks/cluster-bootstrap.md): running `bootstrap-flux`, fetching kubeconfigs, and verifying CSI snapshots
- [Velero WIF](docs/runbooks/velero-wif.md): enrolling local or bare-metal clusters in GCP Workload Identity Federation
- [Velero backup testing](docs/runbooks/velero-testing.md): verifying Velero GCS backups across primary and standby clusters
- [Google Cloud](opentofu/gcp/README.md): OpenTofu stages, state prefixes, and setup scripts
