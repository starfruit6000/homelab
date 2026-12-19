resource "random_id" "homelab" {
  byte_length = 8
}

resource "google_project" "homelab" {
  name            = "homelab-prod"
  project_id      = "homelab-prod-${random_id.homelab.hex}"
  folder_id       = local.prod_folder_id
  billing_account = local.billing_account
  deletion_policy = "DELETE"
}

# Stage 5 uses the homelab project as its own quota project.
resource "google_project_service" "homelab_base_apis" {
  for_each = toset([
    "cloudresourcemanager.googleapis.com",
    "serviceusage.googleapis.com",
  ])

  project = google_project.homelab.project_id
  service = each.value
}
