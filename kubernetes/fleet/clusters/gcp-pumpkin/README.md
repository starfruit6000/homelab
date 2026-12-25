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

## 3. Connect

Players do not need a Cloudflare WARP client, VPN, or private DNS setup.

- Inside the cluster, PumpkinMC is exposed via the `pumpkin` ClusterIP Service (`pumpkin.gcp-pumpkin.svc.cluster.local:25565`).
- For external player access, connect Minecraft Java Edition directly to the public endpoint provided by the direct-access load balancer/endpoint once enabled.

## 4. Retire the Legacy Cloudflare Tunnel and WARP Route

Coordinate this cutover only after verifying a working direct connection to PumpkinMC. Removing the tunnel does not affect the `pumpkin-data` PersistentVolumeClaim, world data, or `mc-monitor` / HPA scaling.

1. Apply the updated manifests and delete the obsolete `SecretProviderClass` resource from the cluster:
   ```sh
   kubectl apply -k kubernetes/fleet/clusters/gcp-pumpkin
   kubectl -n gcp-pumpkin delete secretproviderclass cloudflared-tunnel --ignore-not-found
   ```
   Because `Service.spec.clusterIP` is immutable, if `service/pumpkin` was previously deployed with fixed IP `10.6.65.10` and `kubectl apply` rejects removing `clusterIP`, delete and recreate only the Service (`kubectl -n gcp-pumpkin delete service pumpkin && kubectl apply -k kubernetes/fleet/clusters/gcp-pumpkin`).
2. In Cloudflare Zero Trust Dashboard -> Networks -> Tunnels, open the legacy `gcp-pumpkin` tunnel, remove its `10.6.65.10/32` private network route, revoke/delete its active connectors and tokens, and delete the tunnel.
3. In Cloudflare Zero Trust Dashboard -> Settings -> WARP Client -> Device Settings -> Split Tunnels, remove any split-tunnel rule that was added solely for `10.6.65.10/32`.
4. Remove or update any legacy DNS record that pointed `minecraft.parents-basement.win` to `10.6.65.10`.
5. Delete the legacy tunnel token secret in GCP Secret Manager (and any tunnel-only Secret Manager IAM binding for the `pumpkin` workload identity):
   ```sh
   gcloud secrets delete cloudflared-tunnel-token --project="${PUMPKIN_PROJECT_ID}"
   ```
   Do not carry tunnel-specific Secret Manager resources, IAM bindings, or outputs into the Pumpkin stack under `opentofu/gcp/4-app-infra/`.
