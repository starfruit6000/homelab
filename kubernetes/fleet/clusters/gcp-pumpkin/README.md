# PumpkinMC on GKE Autopilot (ARM64)

Run the commands from the repository root after initializing the [GCP infrastructure](../../../../opentofu/gcp/README.md).

## 1. Fetch GKE Credentials

Set `PUMPKIN_PROJECT_ID` and `WORLD_BUCKET` for the Pumpkin GCP project (from the Pumpkin stack outputs once provisioned under `opentofu/gcp/4-app-infra/`):

```sh
export PUMPKIN_PROJECT_ID="<PUMPKIN_PROJECT_ID>"
export WORLD_BUCKET="gs://<WORLD_IMPORTS_BUCKET>"

gcloud container clusters get-credentials gcp-pumpkin \
  --region europe-west3 \
  --project "${PUMPKIN_PROJECT_ID}" \
  --dns-endpoint
```

## 2. Deploy PumpkinMC & Native Scale-to-Zero

On a fresh cluster, apply `ComputeClass` before the full kustomization. The `StatefulSet` pulls upstream images directly (`busybox:1.37`, `ghcr.io/pumpkin-mc/pumpkin:master`, `itzg/mc-monitor:latest`) and exposes Minecraft via fixed `NodePort` `30565`.

```sh
kubectl apply -f kubernetes/fleet/clusters/gcp-pumpkin/computeclass.yaml
kubectl apply -k kubernetes/fleet/clusters/gcp-pumpkin
```

### Start Server & Update DNS

1. Scale `pumpkin` to `1` and wait for the pod to be ready (`AutoscalingMetric` holds a 5-minute startup grace window and a 5-minute idle shutdown window):

```sh
kubectl -n gcp-pumpkin scale statefulset/pumpkin --replicas=1
kubectl -n gcp-pumpkin rollout status statefulset/pumpkin --timeout=5m
```

2. Get the scheduled node's public IPv4 address:

```sh
NODE_NAME="$(kubectl -n gcp-pumpkin get pod pumpkin-0 -o jsonpath='{.spec.nodeName}')"
kubectl get node "${NODE_NAME}" \
  -o jsonpath='{range .status.addresses[?(@.type=="ExternalIP")]}{.address}{"\n"}{end}' \
  | grep -m1 -E '^[0-9.]+$'
```

3. `pumpkin-dns-sync` automatically updates the Cloud DNS `A` record for `mc.gcp.michalek.sh` (TTL `60`) to that IPv4 address. Join `mc.gcp.michalek.sh` in Minecraft Java (the static `_minecraft._tcp.mc.gcp.michalek.sh` SRV record routes to port `30565`), or join `<IPv4>:30565` directly.

Check the player metric and autoscaler status.

```sh
kubectl -n gcp-pumpkin describe autoscalingmetric pumpkin-players
kubectl -n gcp-pumpkin describe hpa pumpkin
```

### Import an Existing World from GCS

Scale to `0` first so the import Job can mount the RWO PVC.

```sh
kubectl -n gcp-pumpkin scale statefulset/pumpkin --replicas=0 && \
kubectl -n gcp-pumpkin wait --for=delete pod/pumpkin-0 --timeout=2m && \
sed "s|gs://YOUR_WORLD_BUCKET/YOUR_WORLD_PATH|${WORLD_BUCKET}/world|" \
  kubernetes/fleet/clusters/gcp-pumpkin/world-import-job.yaml | kubectl apply -f - && \
kubectl -n gcp-pumpkin wait --for=condition=complete job/world-import --timeout=10m && \
kubectl -n gcp-pumpkin logs job/world-import && \
kubectl -n gcp-pumpkin delete job/world-import
```
