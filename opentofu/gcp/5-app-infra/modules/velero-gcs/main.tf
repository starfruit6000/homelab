terraform {
  required_providers {
    google = {
      source  = "hashicorp/google"
      version = "~> 8.0"
    }
  }
}

locals {
  # The RKE2 Helm release uses the chart's default <release>-server account.
  subject = "system:serviceaccount:velero:velero-server"
  bucket_roles = {
    (var.primary) = "roles/storage.objectUser"
    (var.standby) = "roles/storage.objectViewer"
  }
}

resource "google_project_service" "velero" {
  for_each = toset([
    "iam.googleapis.com",
    "iamcredentials.googleapis.com",
    "sts.googleapis.com",
    "storage.googleapis.com",
  ])

  project = var.project_id
  service = each.value
}

resource "google_storage_bucket" "velero" {
  project                     = var.project_id
  name                        = "${var.project_id}-velero"
  location                    = "europe-west10"
  storage_class               = "STANDARD"
  uniform_bucket_level_access = true
  public_access_prevention    = "enforced"
  force_destroy               = false

  depends_on = [google_project_service.velero["storage.googleapis.com"]]
}

resource "google_service_account" "velero" {
  for_each = local.bucket_roles

  project    = var.project_id
  account_id = "velero-${each.key}"

  depends_on = [google_project_service.velero["iam.googleapis.com"]]
}

resource "google_storage_bucket_iam_member" "velero" {
  for_each = local.bucket_roles

  bucket = google_storage_bucket.velero.name
  role   = each.value
  member = "serviceAccount:${google_service_account.velero[each.key].email}"
}
