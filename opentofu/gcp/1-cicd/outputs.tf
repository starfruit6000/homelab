output "connection_id" {
  description = "Cloud Build 2nd-gen GitHub connection resource ID."
  value       = module.github.cloud_build_repositories_2nd_gen_connection
}

output "repositories" {
  description = "Map of Cloud Build 2nd-gen repository IDs and URLs."
  value       = module.github.cloud_build_repositories_2nd_gen_repositories
}

output "tfplans_bucket" {
  description = "GCS bucket storing immutable tfplan artifacts between plan and apply."
  value       = module.tfplans_bucket.bucket.name
}
