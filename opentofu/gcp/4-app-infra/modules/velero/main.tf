locals {
  subject = "system:serviceaccount:velero:velero-server"
  bucket_roles = {
    (var.primary) = "roles/storage.objectUser"
    (var.standby) = "roles/storage.objectViewer"
  }
}

module "bucket" {
  source  = "terraform-google-modules/cloud-storage/google//modules/simple_bucket"
  version = "~> 12.0"

  name                     = "${var.project_id}-velero"
  project_id               = var.project_id
  location                 = var.location
  storage_class            = "STANDARD"
  public_access_prevention = "enforced"
  versioning               = true
  force_destroy            = var.force_destroy

  lifecycle_rules = [
    {
      action = {
        type = "Delete"
      }
      condition = {
        age                = 30
        with_state         = "ARCHIVED"
        num_newer_versions = 3
      }
    }
  ]
}

resource "google_service_account" "velero" {
  for_each = local.bucket_roles

  project    = var.project_id
  account_id = "velero-${each.key}"
}

resource "google_storage_bucket_iam_member" "velero" {
  for_each = local.bucket_roles

  bucket = module.bucket.bucket.name
  role   = each.value
  member = "serviceAccount:${google_service_account.velero[each.key].email}"
}
