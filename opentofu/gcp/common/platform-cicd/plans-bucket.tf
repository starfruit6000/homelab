# Write-once GCS bucket holding immutable tfplan + plan.txt artifacts between
# Stage 1 (tofu-plan) and Stage 2 (approval-gated tofu-apply-*).
resource "google_storage_bucket" "tfplans" {
  name                        = "${var.project_id}-tfplans"
  project                     = var.project_id
  location                    = var.region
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
}

# tofu-plan gets objectCreator ONLY (write-once: cannot overwrite or delete existing plans).
resource "google_storage_bucket_iam_member" "tfplans_plan_creator" {
  bucket = google_storage_bucket.tfplans.name
  role   = "roles/storage.objectCreator"
  member = "serviceAccount:${data.google_service_account.tofu_plan.email}"
}

# Approval-gated apply SAs get objectViewer ONLY (download + SHA256 verify).
resource "google_storage_bucket_iam_member" "tfplans_apply_viewers" {
  for_each = {
    prod = data.google_service_account.tofu_apply_prod.email
    org  = data.google_service_account.tofu_apply_org.email
  }

  bucket = google_storage_bucket.tfplans.name
  role   = "roles/storage.objectViewer"
  member = "serviceAccount:${each.value}"
}

# Only the privileged admin can read saved binary tfplans (they can contain sensitive values).
resource "google_storage_bucket_iam_member" "tfplans_admin_viewer" {
  bucket = google_storage_bucket.tfplans.name
  role   = "roles/storage.objectViewer"
  member = "user:${var.admin_user}"
}
