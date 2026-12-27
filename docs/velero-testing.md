# Velero Backup Testing

Verify Velero GCS connectivity and backups for a primary (`ReadWrite`) and standby (`ReadOnly`) cluster pair after completing [velero-wif.md](velero-wif.md).

## 1. Select cluster kubeconfigs

Run in `nix develop`:

```bash
# Local VMs
PRIMARY_KUBECONFIG=.vm-state/meddle-local.yaml
STANDBY_KUBECONFIG=.vm-state/animals-local.yaml

# Bare metal
# PRIMARY_KUBECONFIG=.kube/meddle.yaml
# STANDBY_KUBECONFIG=.kube/animals.yaml
```

## 2. Check BackupStorageLocation availability

Both clusters should report `Available`:

```bash
KUBECONFIG="$PRIMARY_KUBECONFIG" kubectl -n velero get backupstoragelocation
KUBECONFIG="$STANDBY_KUBECONFIG" kubectl -n velero get backupstoragelocation
```

## 3. Run a test backup on primary

```bash
KUBECONFIG="$PRIMARY_KUBECONFIG" velero backup create manual-test --include-namespaces arr --wait
KUBECONFIG="$PRIMARY_KUBECONFIG" velero backup describe manual-test --details
```

## 4. Verify standby visibility and clean up

Confirm the `ReadOnly` standby sees `manual-test`, then delete the test backup from the primary:

```bash
KUBECONFIG="$STANDBY_KUBECONFIG" velero backup get
KUBECONFIG="$PRIMARY_KUBECONFIG" velero backup delete manual-test --confirm
```
