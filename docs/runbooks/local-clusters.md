# Local Clusters

Build and run the persistent local VMs for `meddle-local` (`echoes-local`) and `animals-local` (`dogs-local`).

| VM | Cluster | SSH | Kubernetes API | Role |
|---|---|---|---|---|
| `echoes-local` | `meddle-local` | `127.0.0.1:2223` | `127.0.0.1:26443` | Primary (core infra, Envoy Gateway, External DNS, Keycloak, Flux UI SSO, `arr`, `seerr`, `redmanager`) |
| `dogs-local` | `animals-local` | `127.0.0.1:2222` | `127.0.0.1:16443` | Minimal standby (core infra only, no Flux UI route, no apps) |

## Start the VMs

Create persistent `tank` virtual disks once, then build and launch each VM:

```bash
mkdir -p .vm-state
qemu-img create -f qcow2 .vm-state/echoes-local.tank.qcow2 64G
qemu-img create -f qcow2 .vm-state/dogs-local.tank.qcow2 64G

nix build .#nixosConfigurations.echoes-local.config.system.build.vm -o .vm-state/echoes-local-vm
NIX_DISK_IMAGE=.vm-state/echoes-local.qcow2 NIX_TANK_IMAGE=.vm-state/echoes-local.tank.qcow2 \
  .vm-state/echoes-local-vm/bin/run-echoes-local-vm

nix build .#nixosConfigurations.dogs-local.config.system.build.vm -o .vm-state/dogs-local-vm
NIX_DISK_IMAGE=.vm-state/dogs-local.qcow2 NIX_TANK_IMAGE=.vm-state/dogs-local.tank.qcow2 \
  .vm-state/dogs-local-vm/bin/run-dogs-local-vm
```

## Next steps

1. SSH into each VM (`ssh -p 2223 root@127.0.0.1` / `ssh -p 2222 root@127.0.0.1`), complete [installation.md](installation.md), and reboot.
2. Follow [cluster-bootstrap.md](cluster-bootstrap.md) using the Local VMs settings.
3. Follow [velero-wif.md](velero-wif.md) and [velero-testing.md](velero-testing.md) using the Local VMs settings.
