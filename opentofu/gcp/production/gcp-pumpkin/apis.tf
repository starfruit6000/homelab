resource "google_project_service" "this" {
  for_each = toset([
    "compute.googleapis.com",
    "cloudquotas.googleapis.com",
    "container.googleapis.com",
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
