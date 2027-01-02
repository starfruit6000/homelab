# AGENTS.md

Repository guide for AI coding agents working in `homelab`.

## Repository Map & Migration State

- `flake.nix` / `nixos/` — Active pinned Nix flake (devShell + NixOS configs) for `echoes` and `dogs` (NixOS + RKE2).
- `kubernetes/` — Active Kubernetes manifests (FluxCD D2 reference architecture).
- `opentofu/` — Active IaC (`cloudflare-static-records`, `gcp`, `grafana-cloud`, `keycloak`).
- `opentofu/gcp/` — [GCP stages and state layout](opentofu/gcp/README.md). Each stage or environment has its own backend and provider lock file. For local validation, run `tofu init -backend=false -lockfile=readonly` in a fresh copy of the affected root with its local modules. Do not run `tofu apply` as an agent.
- `sops/` — Active SOPS-encrypted OpenTofu secrets managed under `.sops.yaml`.
- `ansible/` — Kept for shared roles and planned MikroTik router/firewall configuration. Debian-host playbooks and roles (`dogs.yaml`, `echoes.yaml`, `clevis`, `common`, `ansible_managed`, `zfs`, `rke2`, `dac`, `alloy`) are legacy/frozen (archived on branch `legacy/debian`); do not add or modify `echoes`/`dogs` config here.
- `debian-install/` — Legacy/frozen Debian preseed installer (replaced by NixOS).
- `.github/workflows/` — Active CI/CD (GitHub Actions + GHCR).

## Hosts & Clusters

| Host | Cluster | Role | Storage Layout |
|---|---|---|---|
| `echoes` (`echoes.home.parents-basement.win`) | `meddle` | Primary ZFS + RKE2 server (Intel VA-API/QSV transcoding) | OS on `/dev/nvme0n1`; 6-disk RAIDZ2 encrypted `tank` (`tank/v3`) |
| `dogs` (`dogs.home.parents-basement.win`) | `animals` | Secondary ZFS + RKE2 server (IPv6 DAC link) | OS on dedicated boot disk; 8-disk RAIDZ2 encrypted `tank` (`tank/v3`) |

## FluxCD D2 Reference Architecture (`kubernetes/`)

- Monorepo layout: `kubernetes/` implements the FluxCD D2 reference architecture (`d2-fleet`, `d2-infra`, `d2-apps`) with all 3 reference repos merged into one repository:
  - `kubernetes/fleet/` (`d2-fleet`: cluster definitions and tenant `ResourceSet`s)
  - `kubernetes/infra/components/` (`d2-infra`: `controllers/` + `configs/` split per component)
  - `kubernetes/apps/components/` (`d2-apps`)
- Delivery model: Clusters reconcile signed per-component OCI artifacts published to `ghcr.io` (`.github/workflows/publish-oci.yml` + keyless Cosign OIDC), not raw Git paths (`GitRepository`).
- Required coupling for new components: Adding an infra or app component requires updating all 3 places:
  1. Manifests under `kubernetes/{infra,apps}/components/<name>/` (`controllers/` + `configs/` split for infra).
  2. Its `ResourceSet` entry in `kubernetes/fleet/tenants/infra.yaml` or `kubernetes/fleet/tenants/apps.yaml`.
  3. Its build/push matrix entry in `.github/workflows/publish-oci.yml`.

## Conventions & Validation

- Commits & versioning: Use Conventional Commits (`feat:`, `fix:`, `refactor:`, `chore:`, `docs:`, `!` for breaking changes) and strict SemVer (`vMAJOR.MINOR.PATCH`).
- PR descriptions: Keep them to 1-2 sentences plus `Closes`/`Refs` links. Track checklists, task breakdowns, and follow-ups in GitHub issues and sub-issues instead.
- Renovate tracking: Any software, container image, Helm chart, provider, or pinned tool with a trackable upstream version must be configured so Renovate can update it (via a built-in manager or a `# renovate:` custom manager entry in `renovate.json`).
- Markdown style: Never use bolding (`**...**` or `__...__`) in markdown files.
- Validation before finishing changes:
  - NixOS: Enter the flake devShell (`nix develop`), check formatting (`nix fmt -- --fail-on-change`), and evaluate target `nixosConfigurations` (`dogs`, `echoes`, `dogs-local`, `echoes-local`).
  - Kubernetes: Run `kustomize build` on modified components/overlays.
  - OpenTofu: Run `tofu fmt -check` and `tofu validate` in modified stacks.
  - Renovate: When adding or updating tracked versions or `renovate.json`, run `renovate-config-validator --strict` and `renovate --platform=local --dry-run=extract` inside `nix develop` to confirm Renovate detects the dependency and its `currentValue`.
