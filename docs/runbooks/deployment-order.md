# Deployment Order

Follow these steps in order when standing up the homelab.

1. Google Cloud infrastructure
   - Follow [opentofu/gcp/README.md](../../opentofu/gcp/README.md) (`0-bootstrap` -> `1-cicd` -> `2-org` -> `3-projects` -> `4-app-infra/velero-dev` and `4-app-infra/velero-prod`).

2. Local VM clusters (`echoes-local` / `meddle-local` and `dogs-local` / `animals-local`)
   - Start VMs on `t14gen3` via [starfruit6000/nixos-config](https://github.com/starfruit6000/nixos-config) (`sudo systemctl start echoes-local dogs-local`)
   - Provision ZFS: [installation.md](installation.md)
   - Bootstrap Flux, fetch kubeconfigs, and verify CSI snapshots: [cluster-bootstrap.md](cluster-bootstrap.md) (Local VMs settings)

3. Local WIF setup and Velero testing (`velero-dev`)
   - Enroll WIF: [velero-wif.md](velero-wif.md) (Local VMs settings)
   - Verify backups: [velero-testing.md](velero-testing.md) (Local VMs settings)

4. Bare-metal clusters (`dogs` / `animals` secondary first, then `echoes` / `meddle` primary)
   - Install NixOS and provision ZFS: [installation.md](installation.md)
   - Bootstrap Flux, fetch kubeconfigs, and verify CSI snapshots: [cluster-bootstrap.md](cluster-bootstrap.md) (Bare metal settings)

5. Bare-metal WIF setup and Velero testing (`velero-prod`)
   - Enroll WIF: [velero-wif.md](velero-wif.md) (Bare metal settings)
   - Verify backups: [velero-testing.md](velero-testing.md) (Bare metal settings)
