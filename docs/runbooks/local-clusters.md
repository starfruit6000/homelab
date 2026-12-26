# Local Clusters

Run `meddle-local` on the persistent `echoes-local` VM as the primary local cluster and `animals-local` on `dogs-local` as a minimal standby.

## Cluster topology

| VM | Cluster | Role | SSH | Kubernetes API | Workloads |
|---|---|---|---|---|---|
| `echoes-local` | `meddle-local` | Primary local cluster | `127.0.0.1:2223` | `127.0.0.1:26443` | Core infra, Envoy Gateway, External DNS, Keycloak with PostgreSQL, Flux UI with SSO, apps (`arr`, `seerr`, `redmanager`) |
| `dogs-local` | `animals-local` | Minimal standby | `127.0.0.1:2222` | `127.0.0.1:16443` | Core infra only (`rbac`, `cert-manager`, `openebs` and CSI snapshot controller, `cnpg-system`, `external-secrets`, `velero`); managed via `kubectl` and `flux` CLI |

Core infra on both local clusters excludes `alloy`, `node-feature-discovery`, and `inteldeviceplugins-system`. Local PVC claims under `meddle-local` are sized to fit within a 64 GiB `tank` virtual disk while preserving the `zfstank` StorageClass and inherited encryption under `tank/v3`.

## Start the VMs

Create a persistent `tank` virtual disk image for each VM (one-time setup):

```bash
mkdir -p .vm-state
qemu-img create -f qcow2 .vm-state/echoes-local.tank.qcow2 64G
qemu-img create -f qcow2 .vm-state/dogs-local.tank.qcow2 64G
```

Build and launch each VM in its own terminal:

```bash
# echoes-local (meddle-local)
nix build .#nixosConfigurations.echoes-local.config.system.build.vm -o .vm-state/echoes-local-vm
NIX_DISK_IMAGE=.vm-state/echoes-local.qcow2 \
  NIX_TANK_IMAGE=.vm-state/echoes-local.tank.qcow2 \
  .vm-state/echoes-local-vm/bin/run-echoes-local-vm
```

```bash
# dogs-local (animals-local)
nix build .#nixosConfigurations.dogs-local.config.system.build.vm -o .vm-state/dogs-local-vm
NIX_DISK_IMAGE=.vm-state/dogs-local.qcow2 \
  NIX_TANK_IMAGE=.vm-state/dogs-local.tank.qcow2 \
  .vm-state/dogs-local-vm/bin/run-dogs-local-vm
```

On first boot, SSH into each VM as `root` and follow the [Installation runbook](installation.md) to create `/root/tank_keyfile`, the encrypted `tank` pool on `/dev/disk/by-id/virtio-tank-$(hostname)`, and `tank/v3`, then reboot so `zfs-import-tank.service`, `zfs-mount.service`, and `rke2-server.service` start in order.

```bash
ssh -p 2223 root@127.0.0.1  # echoes-local
ssh -p 2222 root@127.0.0.1  # dogs-local
```

## Configure local kubeconfigs

Fetch `/etc/rancher/rke2/rke2.yaml` from each VM and rewrite the server URL to the forwarded port:

```bash
scp -P 2223 root@127.0.0.1:/etc/rancher/rke2/rke2.yaml .vm-state/meddle-local.yaml
sed -i 's|https://127.0.0.1:6443|https://127.0.0.1:26443|' .vm-state/meddle-local.yaml

scp -P 2222 root@127.0.0.1:/etc/rancher/rke2/rke2.yaml .vm-state/animals-local.yaml
sed -i 's|https://127.0.0.1:6443|https://127.0.0.1:16443|' .vm-state/animals-local.yaml
```

Enter `nix develop` before running `kubectl` and `flux`.

## Verify cluster health and workload placement

Run these checks with `KUBECONFIG=.vm-state/meddle-local.yaml` and `KUBECONFIG=.vm-state/animals-local.yaml`:

```bash
kubectl get nodes
kubectl -n kube-system get pods -l k8s-app=cilium
flux get all -A
```

Exclude `velero` from readiness checks until backup storage is configured.

### Confirm meddle-local primary workloads

```bash
export KUBECONFIG=.vm-state/meddle-local.yaml
kubectl get namespaces
kubectl get httproutes -A
kubectl get clusters.postgresql.cnpg.io -A
kubectl get pvc -A
```

Verify that:

- `envoy-gateway-system`, `external-dns`, `keycloak`, `arr`, `seerr`, and `redmanager` are reconciled and healthy.
- `node-feature-discovery`, `inteldeviceplugins-system`, and `alloy` are absent.
- `https://flux-meddle-local.home.parents-basement.win` authenticates via Keycloak SSO and application routes respond cleanly.

### Confirm animals-local minimal standby

```bash
export KUBECONFIG=.vm-state/animals-local.yaml
kubectl get namespaces
kubectl -n flux-system get httproutes
kubectl get clusters.postgresql.cnpg.io -A
kubectl get pvc -A
```

Verify that:

- Only core infrastructure tenants (`cert-manager`, `openebs`, `cnpg-system`, `external-secrets`, `rbac`, `velero`) are reconciled.
- `envoy-gateway-system`, `external-dns`, `keycloak`, `node-feature-discovery`, `inteldeviceplugins-system`, `alloy`, `arr`, `seerr`, and `redmanager` are absent.
- No `HTTPRoute` exists in `flux-system`, and zero application PVCs or CNPG clusters exist.

## Verify ZFS CSI snapshots and restore

Run on each cluster (`meddle-local` and `animals-local`) to test provisioning, encryption inheritance under `tank/v3`, CSI snapshot, and restore:

```bash
kubectl create namespace snapshot-test
kubectl -n snapshot-test apply -f - <<'EOF'
apiVersion: v1
kind: PersistentVolumeClaim
metadata:
  name: snap-source
spec:
  accessModes:
    - ReadWriteOnce
  storageClassName: zfstank
  resources:
    requests:
      storage: 1Gi
---
apiVersion: v1
kind: Pod
metadata:
  name: snap-writer
spec:
  restartPolicy: Never
  containers:
    - name: writer
      image: busybox:1.37
      command: ["sh", "-c", "echo snapshot-ok > /data/check.txt && sync"]
      volumeMounts:
        - name: data
          mountPath: /data
  volumes:
    - name: data
      persistentVolumeClaim:
        claimName: snap-source
EOF
kubectl -n snapshot-test wait --for=jsonpath='{.status.phase}'=Succeeded pod/snap-writer --timeout=120s
```

Create a `VolumeSnapshot`, restore it to a new PVC, verify the test file, and clean up:

```bash
kubectl -n snapshot-test apply -f - <<'EOF'
apiVersion: snapshot.storage.k8s.io/v1
kind: VolumeSnapshot
metadata:
  name: snap-source-snap
spec:
  volumeSnapshotClassName: zfstank-snapshot-class
  source:
    persistentVolumeClaimName: snap-source
EOF
kubectl -n snapshot-test wait --for=jsonpath='{.status.readyToUse}'=true volumesnapshot/snap-source-snap --timeout=120s

kubectl -n snapshot-test apply -f - <<'EOF'
apiVersion: v1
kind: PersistentVolumeClaim
metadata:
  name: snap-restore
spec:
  accessModes:
    - ReadWriteOnce
  storageClassName: zfstank
  dataSource:
    name: snap-source-snap
    kind: VolumeSnapshot
    apiGroup: snapshot.storage.k8s.io
  resources:
    requests:
      storage: 1Gi
---
apiVersion: v1
kind: Pod
metadata:
  name: snap-reader
spec:
  restartPolicy: Never
  containers:
    - name: reader
      image: busybox:1.37
      command: ["cat", "/data/check.txt"]
      volumeMounts:
        - name: data
          mountPath: /data
  volumes:
    - name: data
      persistentVolumeClaim:
        claimName: snap-restore
EOF
kubectl -n snapshot-test wait --for=jsonpath='{.status.phase}'=Succeeded pod/snap-reader --timeout=120s
kubectl -n snapshot-test logs pod/snap-reader

kubectl delete namespace snapshot-test
```

Confirm on the VM over SSH that every provisioned dataset under `tank/v3` inherits encryption (`encryption=aes-256-gcm`, `encryptionroot=tank`):

```bash
zfs list -r -o name,encryption,encryptionroot,used,avail tank/v3
```

## Verify reboot persistence

Reboot both VMs (`systemctl reboot` over SSH), wait for SSH and the Kubernetes API to return, and re-run the health, workload placement, and ZFS checks to confirm `tank` unlocks automatically, nodes report `Ready`, and persisted data survives reboot.
