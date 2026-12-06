# PumpkinMC on GKE Autopilot (ARM64)

## 1. Fetch GKE Credentials

```sh
cd opentofu/gcp
PUMPKIN_PROJECT_ID="$(tofu -chdir=5-app-infra/envs/production output -raw project_id)"
WORLD_BUCKET="$(tofu -chdir=5-app-infra/envs/production output -raw world_imports_bucket)"

gcloud container clusters get-credentials gcp-pumpkin \
  --region europe-west3 \
  --project "${PUMPKIN_PROJECT_ID}" \
  --dns-endpoint
```

> Note: `service.yaml` is `ClusterIP` and Autopilot nodes are private (no GCP LoadBalancer, static IP, or Cloud NAT). Upstream images are pulled through Artifact Registry remote caches (`dockerhub` and `ghcr`).

## 2. Deploy PumpkinMC

```sh
kubectl apply -k kubernetes/fleet/clusters/gcp-pumpkin
kubectl -n gcp-pumpkin rollout status statefulset/pumpkin --timeout=5m
```

### Optional: Import an Existing World from GCS

Scale to `0` first so the PVC isn't mounted by two pods:

```sh
kubectl -n gcp-pumpkin scale statefulset/pumpkin --replicas=0
gcloud storage cp -r <local-world-path> "${WORLD_BUCKET}/world"
sed "s|gs://YOUR_WORLD_BUCKET/YOUR_WORLD_PATH|${WORLD_BUCKET}/world|" \
  kubernetes/fleet/clusters/gcp-pumpkin/world-import-job.yaml | kubectl apply -f -
kubectl -n gcp-pumpkin logs -f job/world-import
kubectl -n gcp-pumpkin delete job/world-import
kubectl -n gcp-pumpkin scale statefulset/pumpkin --replicas=1
```

## 3. Connect Locally via `kubectl port-forward`

```sh
kubectl -n gcp-pumpkin port-forward svc/pumpkin 25565:25565
```

Connect Minecraft Java Edition to `localhost:25565`.

To stop the server when done:
```sh
kubectl -n gcp-pumpkin scale statefulset/pumpkin --replicas=0
```
