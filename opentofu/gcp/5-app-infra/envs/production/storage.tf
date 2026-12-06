# Managed GCS bucket for uploading/importing Minecraft world archives into gcp-pumpkin.
resource "google_storage_bucket" "world_imports" {
  name                        = "${local.project_id}-world-imports"
  project                     = local.project_id
  location                    = var.region
  storage_class               = "STANDARD"
  uniform_bucket_level_access = true
  public_access_prevention    = "enforced"
  force_destroy               = false

  depends_on = [google_project_service.this["storage.googleapis.com"]]
}

resource "google_storage_bucket_iam_member" "world_importer" {
  bucket = google_storage_bucket.world_imports.name
  role   = "roles/storage.objectViewer"
  member = "principal://iam.googleapis.com/projects/${google_storage_bucket.world_imports.project_number}/locations/global/workloadIdentityPools/${local.project_id}.svc.id.goog/subject/ns/gcp-pumpkin/sa/world-importer"

  depends_on = [google_container_cluster.gcp_pumpkin]
}
