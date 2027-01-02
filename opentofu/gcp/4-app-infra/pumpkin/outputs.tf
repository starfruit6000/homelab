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

output "dns_sync_workflow_id" {
  value = google_workflows_workflow.dns_sync.id
}

output "cloudflare_token_secret_id" {
  value = google_secret_manager_secret.cloudflare_api_token.id
}

output "pumpkin_start_workflow_id" {
  value = google_workflows_workflow.pumpkin_start.id
}

output "pumpkin_start_sa_email" {
  value = google_service_account.pumpkin_start.email
}

output "pumpkin_api_uri" {
  value = google_cloud_run_v2_service.pumpkin_api.uri
}

output "pumpkin_status_domain_records" {
  value = google_cloud_run_domain_mapping.pumpkin_status.status[0].resource_records
}
