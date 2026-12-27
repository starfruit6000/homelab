# Cluster Bootstrap

Bootstrap Flux, fetch kubeconfigs, provision runtime secrets, and verify CSI snapshots and ZFS encryption for a primary/standby cluster pair after completing [installation.md](installation.md) and rebooting both hosts.

## 1. Select cluster target

Run in `nix develop`:

```bash
# Local VMs
PRIMARY_CLUSTER=meddle-local
STANDBY_CLUSTER=animals-local
PRIMARY_HOST=127.0.0.1
STANDBY_HOST=127.0.0.1
PRIMARY_SSH_PORT=2223
STANDBY_SSH_PORT=2222
PRIMARY_API_PORT=26443
STANDBY_API_PORT=16443
PRIMARY_KUBECONFIG=.vm-state/meddle-local.yaml
STANDBY_KUBECONFIG=.vm-state/animals-local.yaml

# Bare metal
# PRIMARY_CLUSTER=meddle
# STANDBY_CLUSTER=animals
# PRIMARY_HOST=echoes.home.parents-basement.win
# STANDBY_HOST=dogs.home.parents-basement.win
# PRIMARY_SSH_PORT=22
# STANDBY_SSH_PORT=22
# PRIMARY_API_PORT=6443
# STANDBY_API_PORT=6443
# PRIMARY_KUBECONFIG=.kube/meddle.yaml
# STANDBY_KUBECONFIG=.kube/animals.yaml
```

## 2. Bootstrap Flux

Run `bootstrap-flux` on each host over SSH:

```bash
ssh -p "$PRIMARY_SSH_PORT" "root@${PRIMARY_HOST}" bootstrap-flux
ssh -p "$STANDBY_SSH_PORT" "root@${STANDBY_HOST}" bootstrap-flux
```

## 3. Fetch kubeconfigs

```bash
mkdir -p "$(dirname "$PRIMARY_KUBECONFIG")" "$(dirname "$STANDBY_KUBECONFIG")"

scp -P "$PRIMARY_SSH_PORT" "root@${PRIMARY_HOST}:/etc/rancher/rke2/rke2.yaml" "$PRIMARY_KUBECONFIG"
sed -i "s|https://127.0.0.1:6443|https://${PRIMARY_HOST}:${PRIMARY_API_PORT}|" "$PRIMARY_KUBECONFIG"

scp -P "$STANDBY_SSH_PORT" "root@${STANDBY_HOST}:/etc/rancher/rke2/rke2.yaml" "$STANDBY_KUBECONFIG"
sed -i "s|https://127.0.0.1:6443|https://${STANDBY_HOST}:${STANDBY_API_PORT}|" "$STANDBY_KUBECONFIG"
```

## 4. Provision runtime secrets

| Namespace | Secret | Keys | Target | Source |
|---|---|---|---|---|
| `cert-manager` | `cloudflare-api-token-secret` | `api-token` | Primary and standby | Cloudflare API Token (`Zone:Zone:Read`, `Zone:DNS:Edit` on `parents-basement.win`), separate token per cluster |
| `external-dns` | `cloudflare-api-key` | `apiKey` | Primary only | Cloudflare API Token (`Zone:Zone:Read`, `Zone:DNS:Edit` on `parents-basement.win`), separate from `cert-manager` |
| `arr` | `qbittorrent-secret` | `WIREGUARD_PRIVATE_KEY`, `QBITTORRENT_USER`, `QBITTORRENT_PASS`, `QBITTORRENT_PASS_HASH` | Primary only | ProtonVPN WireGuard config (`PrivateKey`, port forwarding enabled); qBittorrent WebUI user, password, and PBKDF2-HMAC-SHA512 hash |
| `redmanager` | `redmanager-secret` | `WIREGUARD_PRIVATE_KEY`, `RED_API_KEY` | Primary only | ProtonVPN WireGuard config (`PrivateKey`, port forwarding enabled); `RED_API_KEY` |

Provision `cert-manager` on primary and standby:

```bash
KUBECONFIG="$PRIMARY_KUBECONFIG" kubectl -n cert-manager create secret generic cloudflare-api-token-secret \
  --from-literal="api-token=${PRIMARY_CERT_MANAGER_CLOUDFLARE_API_TOKEN}" \
  --dry-run=client -o yaml | KUBECONFIG="$PRIMARY_KUBECONFIG" kubectl apply -f -

KUBECONFIG="$STANDBY_KUBECONFIG" kubectl -n cert-manager create secret generic cloudflare-api-token-secret \
  --from-literal="api-token=${STANDBY_CERT_MANAGER_CLOUDFLARE_API_TOKEN}" \
  --dry-run=client -o yaml | KUBECONFIG="$STANDBY_KUBECONFIG" kubectl apply -f -
```

Provision primary secrets on `$PRIMARY_KUBECONFIG`:

```bash
KUBECONFIG="$PRIMARY_KUBECONFIG" kubectl -n external-dns create secret generic cloudflare-api-key \
  --from-literal="apiKey=${PRIMARY_EXTERNAL_DNS_CLOUDFLARE_API_TOKEN}" \
  --dry-run=client -o yaml | KUBECONFIG="$PRIMARY_KUBECONFIG" kubectl apply -f -

KUBECONFIG="$PRIMARY_KUBECONFIG" kubectl -n arr create secret generic qbittorrent-secret \
  --from-literal="WIREGUARD_PRIVATE_KEY=${QBITTORRENT_WG_PRIVATE_KEY}" \
  --from-literal="QBITTORRENT_USER=${QBITTORRENT_USER}" \
  --from-literal="QBITTORRENT_PASS=${QBITTORRENT_PASS}" \
  --from-literal="QBITTORRENT_PASS_HASH=${QBITTORRENT_PASS_HASH}" \
  --dry-run=client -o yaml | KUBECONFIG="$PRIMARY_KUBECONFIG" kubectl apply -f -

KUBECONFIG="$PRIMARY_KUBECONFIG" kubectl -n redmanager create secret generic redmanager-secret \
  --from-literal="WIREGUARD_PRIVATE_KEY=${REDMANAGER_WG_PRIVATE_KEY}" \
  --from-literal="RED_API_KEY=${RED_API_KEY}" \
  --dry-run=client -o yaml | KUBECONFIG="$PRIMARY_KUBECONFIG" kubectl apply -f -
```

## 5. Verify CSI snapshots and ZFS encryption

Run against each cluster (`KUBECONFIG="$PRIMARY_KUBECONFIG"` and `KUBECONFIG="$STANDBY_KUBECONFIG"`):

```bash
kubectl create namespace snap-test
kubectl -n snap-test apply -f - <<'EOF'
apiVersion: v1
kind: PersistentVolumeClaim
metadata:
  name: src
spec:
  accessModes: [ReadWriteOnce]
  storageClassName: zfstank
  resources:
    requests:
      storage: 1Gi
---
apiVersion: v1
kind: Pod
metadata:
  name: writer
spec:
  restartPolicy: Never
  containers:
    - name: writer
      image: busybox:latest
      command: ["sh", "-c", "echo ok > /data/test && sync"]
      volumeMounts:
        - name: data
          mountPath: /data
  volumes:
    - name: data
      persistentVolumeClaim:
        claimName: src
EOF
kubectl -n snap-test wait --for=jsonpath='{.status.phase}'=Succeeded pod/writer --timeout=120s
```

Snapshot, restore, verify, and clean up retained PV/VolumeSnapshotContent resources:

```bash
kubectl -n snap-test apply -f - <<'EOF'
apiVersion: snapshot.storage.k8s.io/v1
kind: VolumeSnapshot
metadata:
  name: src-snap
spec:
  volumeSnapshotClassName: zfstank-snapshot-class
  source:
    persistentVolumeClaimName: src
EOF
kubectl -n snap-test wait --for=jsonpath='{.status.readyToUse}'=true volumesnapshot/src-snap --timeout=120s

kubectl -n snap-test apply -f - <<'EOF'
apiVersion: v1
kind: PersistentVolumeClaim
metadata:
  name: dst
spec:
  accessModes: [ReadWriteOnce]
  storageClassName: zfstank
  dataSource:
    name: src-snap
    kind: VolumeSnapshot
    apiGroup: snapshot.storage.k8s.io
  resources:
    requests:
      storage: 1Gi
---
apiVersion: v1
kind: Pod
metadata:
  name: reader
spec:
  restartPolicy: Never
  containers:
    - name: reader
      image: busybox:latest
      command: ["cat", "/data/test"]
      volumeMounts:
        - name: data
          mountPath: /data
  volumes:
    - name: data
      persistentVolumeClaim:
        claimName: dst
EOF
kubectl -n snap-test wait --for=jsonpath='{.status.phase}'=Succeeded pod/reader --timeout=120s
kubectl -n snap-test logs pod/reader

src_pv=$(kubectl -n snap-test get pvc src -o jsonpath='{.spec.volumeName}')
dst_pv=$(kubectl -n snap-test get pvc dst -o jsonpath='{.spec.volumeName}')
vsc=$(kubectl -n snap-test get volumesnapshot src-snap -o jsonpath='{.status.boundVolumeSnapshotContentName}')
kubectl patch pv "$src_pv" -p '{"spec":{"persistentVolumeReclaimPolicy":"Delete"}}'
kubectl patch pv "$dst_pv" -p '{"spec":{"persistentVolumeReclaimPolicy":"Delete"}}'
kubectl patch volumesnapshotcontent "$vsc" --type=merge -p '{"spec":{"deletionPolicy":"Delete"}}'
kubectl -n snap-test delete pod reader writer
kubectl -n snap-test delete pvc dst
kubectl wait --for=delete "pv/$dst_pv" --timeout=120s
kubectl -n snap-test delete volumesnapshot src-snap
kubectl wait --for=delete "volumesnapshotcontent/$vsc" --timeout=120s
kubectl delete namespace snap-test
kubectl wait --for=delete "pv/$src_pv" --timeout=120s
```

Confirm ZFS encryption inheritance on each host:

```bash
ssh -p "$PRIMARY_SSH_PORT" "root@${PRIMARY_HOST}" 'zfs list -r -o name,encryption,encryptionroot tank/v3'
ssh -p "$STANDBY_SSH_PORT" "root@${STANDBY_HOST}" 'zfs list -r -o name,encryption,encryptionroot tank/v3'
```
