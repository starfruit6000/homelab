# PumpkinMC on GKE Autopilot (ARM64, Native 1.37 Scale-to-Zero)

## 1. Provision GCP Infrastructure (OpenTofu)

1. Apply the GCP landing zone from `opentofu/gcp/` (see `opentofu/gcp/README.md`), then read the production outputs:
   ```sh
   cd opentofu/gcp
   PUMPKIN_PROJECT_ID="$(tofu -chdir=5-app-infra/envs/production output -raw project_id)"
   WORLD_BUCKET="$(tofu -chdir=5-app-infra/envs/production output -raw world_imports_bucket)"
   ```
2. Fetch GKE credentials:
   ```sh
   gcloud container clusters get-credentials gcp-pumpkin \
     --region europe-west3 \
     --project "${PUMPKIN_PROJECT_ID}" \
     --dns-endpoint
   ```

> Note: `service.yaml` is `ClusterIP` and Autopilot nodes are private (no GCP LoadBalancer, static IP, or Cloud NAT). Ingress and egress are handled separately.

## 2. Deploy Kubernetes Manifests & Import Your Existing World

1. Upload your existing world archive or directory to the managed GCS bucket:
   ```sh
   gcloud storage cp -r <local-world-path> "${WORLD_BUCKET}/world"
   ```
2. Apply the base manifests (StatefulSet starts at `replicas: 0`):
   ```sh
   kubectl apply -k kubernetes/fleet/clusters/gcp-pumpkin
   ```
3. Run the one-shot GCS world import Job (supports a GCS folder prefix, `.tar.gz`/`.tgz`, or `.zip`):
   ```sh
   sed "s|gs://YOUR_WORLD_BUCKET/YOUR_WORLD_PATH|${WORLD_BUCKET}/world|" \
     kubernetes/fleet/clusters/gcp-pumpkin/world-import-job.yaml | kubectl apply -f -
   kubectl -n gcp-pumpkin logs -f job/world-import
   kubectl -n gcp-pumpkin delete job/world-import
   ```

## 3. Manual Start + Automatic 5-Minute Idle Shutdown

Because GKE 1.37 HPA (`minReplicas: 0`) polls `minecraft_status_players_online_count` via `AutoscalingMetric`, start the server by holding `minReplicas: 1` until `pumpkin-0` is Ready, then returning `minReplicas` to `0`. That hands control back to HPA's `stabilizationWindowSeconds: 300`, so the server shuts down automatically if nobody joins within 5 minutes **or** 5 minutes after the last player disconnects:

```sh
kubectl -n gcp-pumpkin patch hpa pumpkin --type=merge -p '{"spec":{"minReplicas":1}}' && \
kubectl -n gcp-pumpkin rollout status statefulset/pumpkin --timeout=5m && \
kubectl -n gcp-pumpkin patch hpa pumpkin --type=merge -p '{"spec":{"minReplicas":0}}'
```

## 4. Connect Locally via `kubectl port-forward`

```sh
kubectl -n gcp-pumpkin port-forward svc/pumpkin 25565:25565
```

Then connect your Minecraft Java client to `localhost:25565`.

## 5. Verify Metrics & Autoscaling

```sh
kubectl -n gcp-pumpkin describe autoscalingmetric pumpkin-players
kubectl -n gcp-pumpkin describe hpa pumpkin
```
