output "project_id" {
  description = "Production GCP service project ID."
  value       = local.project_id
}

output "gke_cluster_name" {
  description = "Name of the GKE Autopilot cluster."
  value       = google_container_cluster.gcp_pumpkin.name
}

output "gke_region" {
  description = "Region of the GKE Autopilot cluster."
  value       = google_container_cluster.gcp_pumpkin.location
}

output "world_imports_bucket" {
  description = "Managed GCS bucket for Minecraft world archives (readable by ns/gcp-pumpkin/sa/world-importer)."
  value       = "gs://${google_storage_bucket.world_imports.name}"
}

output "dockerhub_registry" {
  description = "Artifact Registry pull-through cache prefix for Docker Hub."
  value       = "${var.region}-docker.pkg.dev/${local.project_id}/${google_artifact_registry_repository.dockerhub.repository_id}"
}

output "ghcr_registry" {
  description = "Artifact Registry pull-through cache prefix for ghcr.io."
  value       = "${var.region}-docker.pkg.dev/${local.project_id}/${google_artifact_registry_repository.ghcr.repository_id}"
}

output "cloudflared_tunnel_secret_name" {
  description = "Secret Manager resource name for the Cloudflare Tunnel token mounted via GKE Secret Manager CSI."
  value       = google_secret_manager_secret.cloudflared_tunnel.name
}
