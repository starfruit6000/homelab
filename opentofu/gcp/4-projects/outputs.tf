output "project_ids" {
  description = "All workload project IDs managed by the project factory (also used as GCS state prefixes)."
  value = merge(
    { for name, p in google_project.existing : name => p.project_id },
    { for name, p in google_project.new : name => p.project_id },
  )
}
