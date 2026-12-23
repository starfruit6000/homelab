# Private GCS bucket for uploading and importing Minecraft world archives into
# gcp-pumpkin. Protected by custom.pumpkinEnforceNonWebPap in 3-projects.
resource "google_storage_bucket" "world_imports" {
  name                        = "${local.project.project_id}-world-imports"
  location                    = local.default_region
  storage_class               = "STANDARD"
  uniform_bucket_level_access = true
  public_access_prevention    = "enforced"
  force_destroy               = false
}

resource "google_storage_bucket_iam_member" "world_importer" {
  bucket = google_storage_bucket.world_imports.name
  role   = "roles/storage.objectViewer"
  member = "principal://iam.googleapis.com/projects/${local.project.project_number}/locations/global/workloadIdentityPools/${local.project.project_id}.svc.id.goog/subject/ns/gcp-pumpkin/sa/world-importer"

  depends_on = [google_container_cluster.gcp_pumpkin]
}

# Dedicated static web bucket for the PumpkinMC player portal. This is the only
# bucket permitted to set public_access_prevention = "inherited" by
# custom.pumpkinEnforceNonWebPap in 3-projects. Writes remain restricted to
# authorized publishers; public access is read-only.
resource "google_storage_bucket" "web" {
  name                        = "${local.project.project_id}-web"
  location                    = local.default_region
  storage_class               = "STANDARD"
  uniform_bucket_level_access = true
  public_access_prevention    = "inherited"
  force_destroy               = false

  website {
    main_page_suffix = "index.html"
  }
}

resource "google_storage_bucket_iam_member" "web_public_read" {
  bucket = google_storage_bucket.web.name
  role   = "roles/storage.objectViewer"
  member = "allUsers"
}
