output "gke_cluster_name" {
  description = "Name of the GKE Autopilot cluster."
  value       = google_container_cluster.gcp_pumpkin.name
}

output "gke_region" {
  description = "Region of the GKE Autopilot cluster."
  value       = google_container_cluster.gcp_pumpkin.location
}

output "pumpkin_static_ip" {
  description = "Reserved regional static IPv4 address for the PumpkinMC LoadBalancer Service and Cloudflare DNS."
  value       = google_compute_address.pumpkin_minecraft.address
}

output "velero_bucket" {
  description = "Velero metadata and Kopia volume data. Retention is managed by Velero."
  value       = "gs://${google_storage_bucket.velero.name}"
}
