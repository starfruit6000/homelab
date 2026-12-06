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
