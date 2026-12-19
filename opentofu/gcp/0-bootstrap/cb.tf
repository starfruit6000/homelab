# Cloud Build CI/CD infrastructure inside common/state (matching upstream 0-bootstrap/cb.tf,
# consolidated into the single seed project to stay within the 5-project billing quota).

resource "google_storage_bucket" "tfplans" {
  name                        = "${google_project.state.project_id}-tfplans"
  project                     = google_project.state.project_id
  location                    = var.cicd_region
  storage_class               = "STANDARD"
  uniform_bucket_level_access = true
  public_access_prevention    = "enforced"
  force_destroy               = false

  versioning {
    enabled = true
  }

  lifecycle_rule {
    action {
      type = "Delete"
    }
    condition {
      age = 7
    }
  }

  depends_on = [google_project_service.services["storage.googleapis.com"]]
}

# Write-once for tofu-plan (cannot overwrite/tamper with uploaded plans).
resource "google_storage_bucket_iam_member" "tfplans_plan_creator" {
  bucket = google_storage_bucket.tfplans.name
  role   = "roles/storage.objectCreator"
  member = "serviceAccount:${google_service_account.tofu_plan.email}"
}

resource "google_storage_bucket_iam_member" "tfplans_apply_viewers" {
  for_each = {
    prod = google_service_account.tofu_apply_prod.email
    org  = google_service_account.tofu_apply_org.email
  }

  bucket = google_storage_bucket.tfplans.name
  role   = "roles/storage.objectViewer"
  member = "serviceAccount:${each.value}"
}

resource "google_storage_bucket_iam_member" "tfplans_admin_viewer" {
  bucket = google_storage_bucket.tfplans.name
  role   = "roles/storage.objectViewer"
  member = local.admin_member
}

# Built-in `cloud-builds` Pub/Sub topic + filtered subscription for PENDING approvals.
resource "google_pubsub_topic" "cloud_builds" {
  project = google_project.state.project_id
  name    = "cloud-builds"

  depends_on = [google_project_service.services["pubsub.googleapis.com"]]
}

resource "google_pubsub_subscription" "pending_approvals" {
  project = google_project.state.project_id
  name    = "cloud-builds-pending-approvals"
  topic   = google_pubsub_topic.cloud_builds.id

  filter                     = "attributes.status = \"PENDING\""
  message_retention_duration = "86400s"
  retain_acked_messages      = false
}
