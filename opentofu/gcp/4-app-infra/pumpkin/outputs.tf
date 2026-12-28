output "cluster_name" {
  value = google_container_cluster.gcp_pumpkin.name
}

output "cluster_location" {
  value = google_container_cluster.gcp_pumpkin.location
}

output "cluster_dns_endpoint" {
  value = google_container_cluster.gcp_pumpkin.control_plane_endpoints_config[0].dns_endpoint_config[0].endpoint
}

output "gke_node_sa_email" {
  value = google_service_account.gke_nodes.email
}

output "world_imports_bucket" {
  value = google_storage_bucket.world_imports.name
}
