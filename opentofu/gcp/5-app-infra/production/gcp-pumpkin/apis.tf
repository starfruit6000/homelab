# compute.googleapis.com and container.googleapis.com are enabled by 4-projects
# (so the GKE Service Agent exists for Shared VPC IAM before 5-app-infra runs).
resource "google_project_service" "this" {
  for_each = toset([
    "cloudquotas.googleapis.com",
    "gkebackup.googleapis.com",
    "iam.googleapis.com",
    "iamcredentials.googleapis.com",
    "secretmanager.googleapis.com",
    "storage.googleapis.com",
    "logging.googleapis.com",
    "monitoring.googleapis.com",
  ])

  project = var.project_id
  service = each.value
}
