output "project_id" {
  description = "Pumpkin GCP project ID."
  value       = local.project.project_id
}

output "region" {
  description = "Default GCP region for Pumpkin resources."
  value       = local.default_region
}

output "gke_cluster_name" {
  description = "Name of the GKE Autopilot cluster."
  value       = google_container_cluster.gcp_pumpkin.name
}

output "gke_dns_endpoint" {
  description = "HTTPS DNS endpoint URL of the GKE Autopilot control plane."
  value       = "https://${google_container_cluster.gcp_pumpkin.control_plane_endpoints_config[0].dns_endpoint_config[0].endpoint}"
}

output "world_imports_bucket" {
  description = "Private GCS bucket for Minecraft world archive imports."
  value       = google_storage_bucket.world_imports.name
}

output "web_bucket" {
  description = "Public read-only GCS bucket hosting the PumpkinMC static web portal."
  value       = google_storage_bucket.web.name
}

output "web_url" {
  description = "Public URL of the PumpkinMC static web portal."
  value       = "https://storage.googleapis.com/${google_storage_bucket.web.name}/index.html"
}

output "manager_api_url" {
  description = "Base URL of the pumpkin-manager Cloud Run service."
  value       = google_cloud_run_v2_service.pumpkin_manager.uri
}

output "manager_service_account" {
  description = "Email of the pumpkin-manager Cloud Run runtime service account."
  value       = google_service_account.pumpkin_manager.email
}

output "scheduler_service_account" {
  description = "Email of the Cloud Scheduler idle cleanup OIDC service account."
  value       = google_service_account.pumpkin_scheduler.email
}

output "ghcr_registry" {
  description = "Artifact Registry remote repository prefix for Cloud Run to pull ghcr.io images."
  value       = "${local.default_region}-docker.pkg.dev/${local.project.project_id}/${google_artifact_registry_repository.ghcr.repository_id}"
}

output "firestore_database" {
  description = "Firestore Native database name storing private player allowlist documents."
  value       = google_firestore_database.default.name
}

output "firestore_players_collection" {
  description = "Firestore collection storing per-player authorization documents (players/<lowercase-email>)."
  value       = "players"
}
