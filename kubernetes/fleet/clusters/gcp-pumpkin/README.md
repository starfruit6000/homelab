# PumpkinMC on GKE Autopilot (ARM64)

Run the commands from the repository root after initializing the [GCP infrastructure](../../../../opentofu/gcp/README.md).

## 1. Fetch GKE Credentials

Set `PUMPKIN_PROJECT_ID` and `WORLD_BUCKET` for the Pumpkin GCP project (from the `opentofu/gcp/4-app-infra/pumpkin` stack outputs):

```sh
export PUMPKIN_PROJECT_ID="<PUMPKIN_PROJECT_ID>"
export WORLD_BUCKET="gs://<WORLD_IMPORTS_BUCKET>"

gcloud container clusters get-credentials gcp-pumpkin \
  --region europe-west10 \
  --project "${PUMPKIN_PROJECT_ID}" \
  --dns-endpoint
```

## 2. Deploy PumpkinMC, RBAC & Native Scale-to-Zero

On a fresh cluster, apply `ComputeClass` before the full kustomization, then substitute `REPLACE_WITH_PUMPKIN_PROJECT_ID` (used by the Cloud Run management service account in `manager-rbac.yaml`) before applying:

```sh
kubectl apply -f kubernetes/fleet/clusters/gcp-pumpkin/computeclass.yaml
kubectl kustomize kubernetes/fleet/clusters/gcp-pumpkin \
  | sed "s|REPLACE_WITH_PUMPKIN_PROJECT_ID|${PUMPKIN_PROJECT_ID}|g" \
  | kubectl apply -f -
```

Notes on runtime-owned resources:

- `StatefulSet/pumpkin` intentionally omits `spec.replicas` because the Cloud Run management API and HPA own the live replica count; re-applying manifests will not reset an active session.
- `Service/pumpkin-public` (`LoadBalancer`, TCP 25565) is created and deleted dynamically by the Cloud Run management API for active sessions and is intentionally omitted from `kustomization.yaml`.

### Verify Management API RBAC

Confirm least-privilege Kubernetes access for `pumpkin-manager@${PUMPKIN_PROJECT_ID}.iam.gserviceaccount.com` after applying the manifests:

```sh
export MANAGER_SA="pumpkin-manager@${PUMPKIN_PROJECT_ID}.iam.gserviceaccount.com"

# Positive checks (all must return "yes")
kubectl auth can-i --as="${MANAGER_SA}" -n gcp-pumpkin get statefulsets/pumpkin
kubectl auth can-i --as="${MANAGER_SA}" -n gcp-pumpkin get statefulsets/pumpkin --subresource=scale
kubectl auth can-i --as="${MANAGER_SA}" -n gcp-pumpkin patch statefulsets/pumpkin --subresource=scale
kubectl auth can-i --as="${MANAGER_SA}" -n gcp-pumpkin update statefulsets/pumpkin --subresource=scale
kubectl auth can-i --as="${MANAGER_SA}" -n gcp-pumpkin get pods
kubectl auth can-i --as="${MANAGER_SA}" -n gcp-pumpkin list pods
kubectl auth can-i --as="${MANAGER_SA}" -n gcp-pumpkin create services
kubectl auth can-i --as="${MANAGER_SA}" -n gcp-pumpkin get services/pumpkin-public
kubectl auth can-i --as="${MANAGER_SA}" -n gcp-pumpkin patch services/pumpkin-public
kubectl auth can-i --as="${MANAGER_SA}" -n gcp-pumpkin update services/pumpkin-public
kubectl auth can-i --as="${MANAGER_SA}" -n gcp-pumpkin delete services/pumpkin-public

# Negative checks (all must return "no")
kubectl auth can-i --as="${MANAGER_SA}" -n gcp-pumpkin get secrets
kubectl auth can-i --as="${MANAGER_SA}" -n gcp-pumpkin list secrets
kubectl auth can-i --as="${MANAGER_SA}" -n gcp-pumpkin get configmaps
kubectl auth can-i --as="${MANAGER_SA}" -n gcp-pumpkin patch statefulsets/pumpkin
kubectl auth can-i --as="${MANAGER_SA}" -n gcp-pumpkin delete statefulsets/pumpkin
kubectl auth can-i --as="${MANAGER_SA}" -n gcp-pumpkin get services/pumpkin
kubectl auth can-i --as="${MANAGER_SA}" -n gcp-pumpkin delete services/pumpkin
kubectl auth can-i --as="${MANAGER_SA}" -n gcp-pumpkin patch horizontalpodautoscalers/pumpkin
kubectl auth can-i --as="${MANAGER_SA}" -n kube-system list pods
kubectl auth can-i --as="${MANAGER_SA}" -n default get secrets
```

`ValidatingAdmissionPolicy/pumpkin-manager-public-service` further restricts `CREATE` and `UPDATE` on `services` in `gcp-pumpkin` by `${MANAGER_SA}` to `Service/pumpkin-public` (`type: LoadBalancer`, selector `app.kubernetes.io/name=pumpkin`, labels `app.kubernetes.io/managed-by=pumpkin-manager` and `app.kubernetes.io/name=pumpkin`, and a single TCP port `25565` targeting `25565`).

### Start Server (Manual Start + Automatic 5-Minute Idle Shutdown)

`AutoscalingMetric` enforces a ~5-minute startup grace window (gated on active `mc-monitor` scrapes so post-shutdown samples cannot bounce replicas `0 -> 1`) and a 5-minute post-disconnect idle window, paired with a 60-second HPA `scaleDown` stabilization window:

```sh
kubectl -n gcp-pumpkin scale statefulset/pumpkin --replicas=1
kubectl -n gcp-pumpkin rollout status statefulset/pumpkin --timeout=5m
```

Check the player metric and autoscaler status:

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

- Inside the cluster, PumpkinMC is exposed via the `pumpkin` ClusterIP Service (`pumpkin.gcp-pumpkin.svc.cluster.local:25565`).
- For external player access, connect Minecraft Java Edition directly to the ephemeral public IP and port `25565` reported by the management API for `Service/pumpkin-public`.
