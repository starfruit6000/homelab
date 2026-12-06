# PumpkinMC on GKE Autopilot (ARM64, Native 1.37 Scale-to-Zero)

## 1. Provision GCP Project & Cluster (OpenTofu)

1. Run stages `0-bootstrap` through `4-projects/envs/production` from `opentofu/gcp/` (see `opentofu/gcp/README.md`) to create the `net-prod` Shared VPC and `gcp-pumpkin` service project:
   ```sh
   cd opentofu/gcp
   PUMPKIN_PROJECT_ID="$(tofu -chdir=4-projects/envs/production output -json project_ids | jq -r '."gcp-pumpkin"')"
   ```
2. Provision the GKE Autopilot cluster (attached to the Shared VPC), static IP, backups, and GCS Workload Identity binding:
   ```sh
   tofu -chdir=5-app-infra/envs/production/gcp-pumpkin init -var="project_id=${PUMPKIN_PROJECT_ID}"
   tofu -chdir=5-app-infra/envs/production/gcp-pumpkin apply \
     -var="project_id=${PUMPKIN_PROJECT_ID}" \
     -var="world_source_bucket=<your-existing-gcs-bucket>"
   tofu -chdir=5-app-infra/envs/production/gcp-pumpkin output pumpkin_static_ip
   ```
3. Point your Cloudflare DNS A record (e.g. in `opentofu/cloudflare-static-records/homelab.tf`) to `pumpkin_static_ip` (`proxied = false`).
4. Fetch GKE credentials:
   ```sh
   gcloud container clusters get-credentials gcp-pumpkin \
     --region europe-west3 \
     --project <gcp-pumpkin-hex> \
     --dns-endpoint
   ```

## 2. Deploy Kubernetes Manifests & Import Your Existing World

1. Apply the base manifests (StatefulSet starts at `replicas: 0`):
   ```sh
   kubectl apply -k kubernetes/fleet/clusters/gcp-pumpkin
   ```
2. Run the one-shot GCS world import Job (supports a GCS folder prefix, `.tar.gz`/`.tgz`, or `.zip`):
   ```sh
   sed 's|gs://YOUR_WORLD_BUCKET/YOUR_WORLD_PATH|gs://<bucket>/<world-path>|' \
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

## 4. Verify Metrics & Autoscaling

```sh
kubectl -n gcp-pumpkin describe autoscalingmetric pumpkin-players
kubectl -n gcp-pumpkin describe hpa pumpkin
```
