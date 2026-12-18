# Secret Manager shell for the Cloudflare Tunnel token (populate the secret version out-of-band
# via `gcloud secrets versions add` so the token never enters OpenTofu state or Git).
resource "google_secret_manager_secret" "cloudflared_tunnel" {
  project   = local.project_id
  secret_id = "cloudflared-tunnel-token"

  # User-managed EU replication to comply with org policy constraints/gcp.resourceLocations.
  replication {
    user_managed {
      replicas {
        location = var.region
      }
    }
  }

  depends_on = [google_project_service.this["secretmanager.googleapis.com"]]
}

resource "google_secret_manager_secret_iam_member" "cloudflared_tunnel" {
  project   = local.project_id
  secret_id = google_secret_manager_secret.cloudflared_tunnel.secret_id
  role      = "roles/secretmanager.secretAccessor"
  member    = "principal://iam.googleapis.com/projects/${google_storage_bucket.world_imports.project_number}/locations/global/workloadIdentityPools/${local.project_id}.svc.id.goog/subject/ns/gcp-pumpkin/sa/pumpkin"

  depends_on = [google_container_cluster.gcp_pumpkin]
}
