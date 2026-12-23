# Homelab

## Runbooks

- [Deployment order](docs/runbooks/deployment-order.md): end-to-end rollout sequence (GCP, local VMs, local WIF, bare metal, production WIF)
- [Installation](docs/runbooks/installation.md): ZFS `tank` pool and keyfile setup for bare-metal hosts and local VMs
- [Local clusters](docs/runbooks/local-clusters.md): building and running the `echoes-local` and `dogs-local` VMs
- [Cluster bootstrap](docs/runbooks/cluster-bootstrap.md): running `bootstrap-flux`, fetching kubeconfigs, and verifying CSI snapshots
- [Velero WIF](docs/runbooks/velero-wif.md): enrolling local or bare-metal clusters in GCP Workload Identity Federation
- [Velero backup testing](docs/runbooks/velero-testing.md): verifying Velero GCS backups across primary and standby clusters
- [PumpkinMC](docs/runbooks/pumpkin.md): player guide, access control, GCS policy verification/rollback, idle cleanup, and E2E verification for on-demand Minecraft on GCP
- [Google Cloud](opentofu/gcp/README.md): OpenTofu stages, state prefixes, and setup scripts
