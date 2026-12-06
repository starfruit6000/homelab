output "gke_cluster_name" {
  description = "Name of the GKE Autopilot cluster."
  value       = google_container_cluster.gcp_pumpkin.name
}

output "gke_region" {
  description = "Region of the GKE Autopilot cluster."
  value       = google_container_cluster.gcp_pumpkin.location
}
