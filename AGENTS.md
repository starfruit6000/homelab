# AGENTS.md

Repository guide for AI coding agents working in `homelab`.

## Repository Map & Migration State

- `flake.nix` / `nixos/` — **Active** pinned Nix flake (devShell + NixOS configs) for `echoes` and `dogs` (NixOS + RKE2).
- `kubernetes/` — **Active** Kubernetes manifests (FluxCD D2 reference architecture).
- `opentofu/` — **Active** IaC (`cloudflare-static-records`, `gcp-lab-pl`, `gcp-org`, `grafana-cloud`, `keycloak`).
- `sops/` — **Active** SOPS-encrypted secrets managed under `.sops.yaml`.
- `ansible/` — Kept for `money` (`ansible/money.yaml`) and planned MikroTik router/firewall configuration. Debian-host playbooks and roles (`dogs.yaml`, `echoes.yaml`, `clevis`, `common`, `ansible_managed`, `zfs`, `rke2`, `dac`, `alloy`) are **legacy/frozen** (archived on branch `legacy/debian`); do not add or modify `echoes`/`dogs` config here.
- `debian-install/` — **Legacy/frozen** Debian preseed installer (replaced by NixOS).
- `.github/workflows/` — **Active** CI/CD (GitHub Actions + GHCR). `.gitlab-ci.yml` is a legacy leftover; do not extend it.

## Hosts & Clusters

| Host | Cluster | Role | Storage Layout |
|---|---|---|---|
| `echoes` (`echoes.home.parents-basement.win`) | `meddle` | Primary ZFS + RKE2 server (Intel VA-API/QSV transcoding) | OS on `/dev/nvme0n1`; 6-disk RAIDZ2 encrypted `tank` (`tank/active`, `tank/non-failover/meddle`) |
| `dogs` (`dogs.home.parents-basement.win`) | `animals` | Secondary ZFS + RKE2 server (`syncoid` pull over IPv6 DAC link) | OS on dedicated boot disk; 8-disk RAIDZ2 encrypted `tank` (`tank/passive`) |
| `money` | — | Standalone Debian host (EAC / NFS-TLS client) | Managed via `ansible/money.yaml` |

## FluxCD D2 Reference Architecture (`kubernetes/`)

- **Monorepo layout:** `kubernetes/` implements the **FluxCD D2 reference architecture** (`d2-fleet`, `d2-infra`, `d2-apps`) with all 3 reference repos merged into one repository:
  - `kubernetes/fleet/` (`d2-fleet`: cluster definitions and tenant `ResourceSet`s)
  - `kubernetes/infra/components/` (`d2-infra`: `controllers/` + `configs/` split per component)
  - `kubernetes/apps/components/` (`d2-apps`)
- **Delivery model:** Clusters reconcile **signed per-component OCI artifacts** published to `ghcr.io` (`.github/workflows/publish-oci.yml` + keyless Cosign OIDC), **not** raw Git paths (`GitRepository`).
- **Required coupling for new components:** Adding an infra or app component requires updating all 3 places:
  1. Manifests under `kubernetes/{infra,apps}/components/<name>/` (`controllers/` + `configs/` split for infra).
  2. Its `ResourceSet` entry in `kubernetes/fleet/tenants/infra.yaml` or `kubernetes/fleet/tenants/apps.yaml`.
  3. Its build/push matrix entry in `.github/workflows/publish-oci.yml`.

## Safety Guardrails

- **Protect ZFS `tank` disks:** Never include `tank` WWN drives (`/dev/disk/by-id/wwn-*`) in `disko`, partitioning, or install targets. Always identify OS disks by `/dev/disk/by-id/...` (never `/dev/sda`). Never run `zpool upgrade` or destructive `zpool`/`zfs` operations without explicit user confirmation.
- **Secrets:** Never commit plaintext secrets, unencrypted `kube_config`, or `.env` files. Encrypt secret files according to `.sops.yaml` `creation_rules` (`*.enc.yaml`, `kube_config.enc`).
- **GitHub / GHCR only:** This repo migrated from GitLab to GitHub. Do not add `gitlab.com`, `registry.gitlab.com`, or GitLab OIDC references.
- **No unprompted live mutations:** Do not run `tofu apply`, live host `nixos-rebuild switch`, or destructive cluster/storage commands unless explicitly asked.

## Conventions & Validation

- **Commits & versioning:** Use **Conventional Commits** (`feat:`, `fix:`, `refactor:`, `chore:`, `docs:`, `!` for breaking changes) and strict SemVer (`vMAJOR.MINOR.PATCH`).
- **Validation before finishing changes:**
  - **NixOS:** Enter the flake devShell (`nix develop`), check formatting (`nix fmt -- --fail-on-change`), and evaluate target `nixosConfigurations` (`dogs`, `echoes`, `dogs-local`, `echoes-local`).
  - **Kubernetes:** Run `kustomize build` on modified components/overlays.
  - **OpenTofu:** Run `tofu fmt -check` and `tofu validate` in modified stacks.
