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

On a fresh cluster, apply `ComputeClass` before the full kustomization.

```sh
kubectl apply -f kubernetes/fleet/clusters/gcp-pumpkin/computeclass.yaml
kubectl apply -k kubernetes/fleet/clusters/gcp-pumpkin
```

### Start Server (Manual Start + Automatic 5-Minute Idle Shutdown)

`AutoscalingMetric` enforces a 5-minute startup grace window and a 5-minute post-disconnect idle window, so starting the server is a single command:

```sh
kubectl -n gcp-pumpkin scale statefulset/pumpkin --replicas=1
kubectl -n gcp-pumpkin rollout status statefulset/pumpkin --timeout=5m
```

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
