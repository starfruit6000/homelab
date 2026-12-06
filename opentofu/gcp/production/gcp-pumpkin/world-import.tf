resource "google_storage_bucket_iam_member" "world_importer" {
  count = var.world_source_bucket != "" ? 1 : 0

  bucket = var.world_source_bucket
  role   = "roles/storage.objectViewer"
  member = "principal://iam.googleapis.com/projects/${data.google_project.this.number}/locations/global/workloadIdentityPools/${var.project_id}.svc.id.goog/subject/ns/gcp-pumpkin/sa/world-importer"

  depends_on = [google_container_cluster.gcp_pumpkin]
}
