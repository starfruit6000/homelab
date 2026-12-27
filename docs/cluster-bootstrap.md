# Cluster Bootstrap

Bootstrap Flux, fetch the kubeconfig, provision runtime secrets, and verify CSI snapshots and ZFS encryption for a cluster after completing [installation.md](installation.md) and rebooting the host. Run this runbook once per cluster.

## 1. Select cluster target

Run in `nix develop`:

```bash
# meddle-local (primary, local VM)
HOST=127.0.0.1
SSH_PORT=2223
API_PORT=26443
export KUBECONFIG=.vm-state/meddle-local.yaml

# animals-local (standby, local VM)
# HOST=127.0.0.1
# SSH_PORT=2222
# API_PORT=16443
# export KUBECONFIG=.vm-state/animals-local.yaml

# meddle (primary, bare metal)
# HOST=echoes.home.parents-basement.win
# SSH_PORT=22
# API_PORT=6443
# export KUBECONFIG=.kube/meddle.yaml

# animals (standby, bare metal)
# HOST=dogs.home.parents-basement.win
# SSH_PORT=22
# API_PORT=6443
# export KUBECONFIG=.kube/animals.yaml
```

## 2. Bootstrap Flux

```bash
ssh -p "$SSH_PORT" "gorgonzola5000@${HOST}" sudo bootstrap-flux
```

## 3. Fetch kubeconfig

```bash
mkdir -p "$(dirname "$KUBECONFIG")"
(umask 077 && ssh -p "$SSH_PORT" "gorgonzola5000@${HOST}" sudo cat /etc/rancher/rke2/rke2.yaml > "$KUBECONFIG")
sed -i "s|https://127.0.0.1:6443|https://${HOST}:${API_PORT}|" "$KUBECONFIG"
```

## 4. Provision runtime secrets

| Namespace | Secret | Keys | Target | Source |
|---|---|---|---|---|
| `cert-manager` | `cloudflare-api-token-secret` | `api-token` | Primary and standby | Cloudflare API Token (`Zone:Zone:Read`, `Zone:DNS:Edit` on `parents-basement.win`), separate token per cluster |
| `alloy` | `alloy` | `GRAFANA_CLOUD_TOKEN`, `GRAFANA_CLOUD_PROMETHEUS_URL`, `GRAFANA_CLOUD_PROMETHEUS_USER`, `GRAFANA_CLOUD_LOKI_URL`, `GRAFANA_CLOUD_LOKI_USER` | Primary and standby | Grafana Cloud Access Policy token (`metrics:write`, `logs:write`, separate token per cluster) and stack Prometheus/Loki endpoints and user IDs |
| `external-dns` | `cloudflare-api-key` | `apiKey` | Primary only | Cloudflare API Token (`Zone:Zone:Read`, `Zone:DNS:Edit` on `parents-basement.win`), separate from `cert-manager` |
| `arr` | `qbittorrent-secret` | `WIREGUARD_PRIVATE_KEY` | Primary only | ProtonVPN WireGuard config (`PrivateKey`, port forwarding enabled) |
| `redmanager` | `redmanager-secret` | `WIREGUARD_PRIVATE_KEY`, `RED_API_KEY` | Primary only | ProtonVPN WireGuard config (`PrivateKey`, port forwarding enabled); `RED_API_KEY` |

### Primary and standby

#### `cert-manager` (`cloudflare-api-token-secret`)

Create a separate Cloudflare API token for each cluster:

1. Open the Cloudflare Dashboard and navigate to My Profile -> API Tokens -> Create Token -> Create Custom Token.
2. Under Permissions, add `Zone:Zone:Read` and `Zone:DNS:Edit`.
3. Under Zone Resources, select `Include` -> `Specific zone` -> `parents-basement.win`.
4. Create the token and export it as `CERT_MANAGER_CLOUDFLARE_API_TOKEN`.

#### `alloy` (`alloy`)

Retrieve the Prometheus and Loki endpoints and user IDs for the `parentsxbasement` Grafana Cloud stack, and create a separate Access Policy token for each cluster:

1. Prometheus (`GRAFANA_CLOUD_PROMETHEUS_URL`, `GRAFANA_CLOUD_PROMETHEUS_USER`): open `https://grafana.com/orgs/parentsxbasement/hosted-metrics/3144080`. Copy the Remote Write Endpoint (must end in `/api/prom/push`) as `GRAFANA_CLOUD_PROMETHEUS_URL` and the Username / Instance ID as `GRAFANA_CLOUD_PROMETHEUS_USER`.
2. Loki (`GRAFANA_CLOUD_LOKI_URL`, `GRAFANA_CLOUD_LOKI_USER`): open `https://grafana.com/orgs/parentsxbasement`, select stack `parentsxbasement`, then Loki -> Details. Copy the Loki URL and append `/loki/api/v1/push` as `GRAFANA_CLOUD_LOKI_URL`, and copy User as `GRAFANA_CLOUD_LOKI_USER`.
3. Access Policy token (`GRAFANA_CLOUD_TOKEN`): open `https://grafana.com/orgs/parentsxbasement`, navigate to Security -> Access Policies, and create an access policy scoped to the `parentsxbasement` stack with `metrics:write` and `logs:write`. Add a token (one separate token per cluster) and export it as `GRAFANA_CLOUD_TOKEN`.

Apply the primary and standby secrets:

```bash
kubectl -n cert-manager create secret generic cloudflare-api-token-secret \
  --from-literal="api-token=${CERT_MANAGER_CLOUDFLARE_API_TOKEN}" \
  --dry-run=client -o yaml | kubectl apply -f -

kubectl -n alloy create secret generic alloy \
  --from-literal="GRAFANA_CLOUD_TOKEN=${GRAFANA_CLOUD_TOKEN}" \
  --from-literal="GRAFANA_CLOUD_PROMETHEUS_URL=${GRAFANA_CLOUD_PROMETHEUS_URL}" \
  --from-literal="GRAFANA_CLOUD_PROMETHEUS_USER=${GRAFANA_CLOUD_PROMETHEUS_USER}" \
  --from-literal="GRAFANA_CLOUD_LOKI_URL=${GRAFANA_CLOUD_LOKI_URL}" \
  --from-literal="GRAFANA_CLOUD_LOKI_USER=${GRAFANA_CLOUD_LOKI_USER}" \
  --dry-run=client -o yaml | kubectl apply -f -
```

### Primary only (`meddle`, `meddle-local`)

#### `external-dns` (`cloudflare-api-key`)

Create a dedicated Cloudflare API token separate from the `cert-manager` token:

1. Open the Cloudflare Dashboard and navigate to My Profile -> API Tokens -> Create Token -> Create Custom Token.
2. Under Permissions, add `Zone:Zone:Read` and `Zone:DNS:Edit`.
3. Under Zone Resources, select `Include` -> `Specific zone` -> `parents-basement.win`.
4. Create the token and export it as `EXTERNAL_DNS_CLOUDFLARE_API_TOKEN`.

#### `arr` (`qbittorrent-secret`)

1. Open the ProtonVPN Account portal (`https://account.protonvpn.com`) and navigate to Downloads -> WireGuard configuration -> Create configuration.
2. Select a P2P server, enable `NAT-PMP (Port Forwarding)`, and leave `Moderate NAT` off.
3. Click Create and download the `.conf` file.
4. Copy the `PrivateKey` value from the `[Interface]` section and export it as `QBITTORRENT_WG_PRIVATE_KEY`.

#### `redmanager` (`redmanager-secret`)

1. In the ProtonVPN Account portal (`https://account.protonvpn.com`), create a separate WireGuard configuration following the same steps (P2P server, `NAT-PMP (Port Forwarding)` enabled, `Moderate NAT` off), download the `.conf` file, and export `PrivateKey` from `[Interface]` as `REDMANAGER_WG_PRIVATE_KEY`.
2. Export `RED_API_KEY` in your shell.

Apply the primary-only secrets:

```bash
kubectl -n external-dns create secret generic cloudflare-api-key \
  --from-literal="apiKey=${EXTERNAL_DNS_CLOUDFLARE_API_TOKEN}" \
  --dry-run=client -o yaml | kubectl apply -f -

kubectl -n arr create secret generic qbittorrent-secret \
  --from-literal="WIREGUARD_PRIVATE_KEY=${QBITTORRENT_WG_PRIVATE_KEY}" \
  --dry-run=client -o yaml | kubectl apply -f -

kubectl -n redmanager create secret generic redmanager-secret \
  --from-literal="WIREGUARD_PRIVATE_KEY=${REDMANAGER_WG_PRIVATE_KEY}" \
  --from-literal="RED_API_KEY=${RED_API_KEY}" \
  --dry-run=client -o yaml | kubectl apply -f -
```

## 5. Verify CSI snapshots and ZFS encryption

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

Confirm ZFS encryption inheritance on the host:

```bash
ssh -p "$SSH_PORT" "gorgonzola5000@${HOST}" 'sudo zfs list -r -o name,encryption,encryptionroot tank/v3'
```
