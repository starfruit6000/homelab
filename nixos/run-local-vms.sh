#!/usr/bin/env bash
set -euo pipefail
umask 077

cd "$(dirname "${BASH_SOURCE[0]}")/.."
runtime_dir=$(mktemp -d)
trap 'rm -rf -- "$runtime_dir"' EXIT
mkdir "$runtime_dir/shared-xchg"

for cluster in animals-local meddle-local; do
  secret="$runtime_dir/shared-xchg/$cluster-flux-secret.yaml"
  if ! sops decrypt "sops/$cluster/flux-secret.enc.yaml" > "$secret"; then
    rm -f "$secret"
    printf 'Starting %s without its Flux SOPS secret. Encrypted resources require the decryption key.\n' "$cluster" >&2
  fi
done

XDG_RUNTIME_DIR="$runtime_dir" ./result/bin/nixos-run-vms "$@"
