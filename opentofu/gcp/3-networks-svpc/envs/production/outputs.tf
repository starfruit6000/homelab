output "prod_host_project_id" {
  description = "Shared VPC host project ID for production/."
  value       = google_project.net_prod.project_id
}

output "prod_network_id" {
  description = "Full resource ID of the production Shared VPC."
  value       = google_compute_network.prod.id
}

output "prod_gke_subnet_id" {
  description = "Full resource ID of the Shared VPC GKE subnetwork."
  value       = google_compute_subnetwork.gke_eu_west3.id
}

output "prod_gke_subnet_name" {
  description = "Short name of the Shared VPC GKE subnetwork."
  value       = google_compute_subnetwork.gke_eu_west3.name
}

output "prod_gke_subnet_region" {
  description = "Region of the Shared VPC GKE subnetwork."
  value       = google_compute_subnetwork.gke_eu_west3.region
}

output "prod_gke_pods_range_name" {
  value = "pods"
}

output "prod_gke_services_range_name" {
  value = "services"
}
