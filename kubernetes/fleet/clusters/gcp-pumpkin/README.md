# PumpkinMC on GKE Autopilot (ARM64)

Run the commands from the repository root after initializing the [production application infrastructure](../../../../opentofu/gcp/README.md).

## 1. Fetch GKE Credentials

```sh
PUMPKIN_PROJECT_ID="$(tofu -chdir=opentofu/gcp/5-app-infra/envs/production output -raw project_id)"
WORLD_BUCKET="$(tofu -chdir=opentofu/gcp/5-app-infra/envs/production output -raw world_imports_bucket)"

gcloud container clusters get-credentials gcp-pumpkin \
  --region europe-west3 \
  --project "${PUMPKIN_PROJECT_ID}" \
  --dns-endpoint
```

## 2. Configure Cloudflare Zero Trust Tunnel (WARP Private Network)

1. In Cloudflare Zero Trust Dashboard → Networks → Tunnels, create a tunnel (e.g. `gcp-pumpkin`) and copy its Tunnel Token.
2. In the tunnel's Private Network tab, add CIDR `10.6.65.10/32` (matches `service.yaml`'s fixed `clusterIP`).
3. In Settings → WARP Client → Device Settings → Split Tunnels, make sure `10.6.65.10/32` is routed through WARP (if using Exclude mode, ensure `10.0.0.0/8` does not exclude `10.6.65.10/32`, or switch to Include mode and add `10.6.65.10/32`).
4. *(Optional friendly hostname)* Point `minecraft.parents-basement.win` (`A` record, `proxied = false`) to `10.6.65.10` — only reachable by invited WARP clients.
5. Store the tunnel token in GCP Secret Manager. The GKE Secret Manager CSI driver mounts it directly into `cloudflared`.
   ```sh
   printf '%s' '<YOUR_CLOUDFLARE_TUNNEL_TOKEN>' | \
     gcloud secrets versions add cloudflared-tunnel-token \
       --project="${PUMPKIN_PROJECT_ID}" \
       --data-file=-
   ```

## 3. Deploy PumpkinMC & Native Scale-to-Zero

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

## 4. Connect (Friends via Cloudflare WARP)

1. Install the Cloudflare WARP client and log into your Zero Trust team (`parents-basement.win`).
2. Turn WARP ON.
3. Connect Minecraft Java Edition to `10.6.65.10:25565` (or `minecraft.parents-basement.win:25565` if DNS is pointed to `10.6.65.10`).
