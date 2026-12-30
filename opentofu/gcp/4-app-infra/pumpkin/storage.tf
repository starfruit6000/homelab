resource "google_storage_bucket" "world_imports" {
  name                        = "${local.project.project_id}-world-imports"
  location                    = local.default_region
  storage_class               = "STANDARD"
  public_access_prevention    = "enforced"
  uniform_bucket_level_access = true
  force_destroy               = false
}

resource "google_storage_bucket_iam_member" "world_importer" {
  bucket = google_storage_bucket.world_imports.name
  role   = "roles/storage.objectViewer"
  member = "principal://iam.googleapis.com/projects/${local.project.project_number}/locations/global/workloadIdentityPools/${local.project.project_id}.svc.id.goog/subject/ns/gcp-pumpkin/sa/world-importer"

  depends_on = [google_container_cluster.gcp_pumpkin]

  lifecycle {
    replace_triggered_by = [google_storage_bucket.world_imports]
  }
}
