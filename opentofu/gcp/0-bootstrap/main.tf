resource "google_folder" "bootstrap" {
  display_name        = "bootstrap"
  parent              = "organizations/${var.org_id}"
  deletion_protection = true
}

module "bootstrap" {
  source  = "terraform-google-modules/bootstrap/google"
  version = "~> 13.1"

  org_id                  = var.org_id
  folder_id               = google_folder.bootstrap.id
  billing_account         = var.billing_account
  group_org_admins        = var.group_org_admins
  group_billing_admins    = var.group_billing_admins
  default_region          = var.default_region
  sa_enable_impersonation = true

  activate_apis = [
    "billingbudgets.googleapis.com",
    "cloudbilling.googleapis.com",
    "cloudbuild.googleapis.com",
    "cloudresourcemanager.googleapis.com",
    "compute.googleapis.com",
    "dns.googleapis.com",
    "iam.googleapis.com",
    "logging.googleapis.com",
    "monitoring.googleapis.com",
    "orgpolicy.googleapis.com",
    "secretmanager.googleapis.com",
    "serviceusage.googleapis.com",
    "siteverification.googleapis.com",
    "storage.googleapis.com",
  ]
}

resource "google_project_iam_member" "terraform_sa_seed_cicd" {
  for_each = toset([
    "roles/cloudbuild.builds.editor",
    "roles/cloudbuild.connectionAdmin",
    "roles/dns.admin",
    "roles/iam.roleAdmin",
    "roles/logging.logWriter",
    "roles/resourcemanager.projectDeleter",
    "roles/secretmanager.admin",
    "roles/serviceusage.serviceUsageAdmin",
    "roles/serviceusage.serviceUsageConsumer",
    "roles/storage.admin",
  ])

  project = module.bootstrap.seed_project_id
  role    = each.value
  member  = "serviceAccount:${module.bootstrap.terraform_sa_email}"
}

resource "time_sleep" "terraform_sa_role_admin_propagation" {
  create_duration = "30s"

  depends_on = [google_project_iam_member.terraform_sa_seed_cicd]
}

resource "google_project_iam_custom_role" "storage_objects_lister" {
  project     = module.bootstrap.seed_project_id
  role_id     = "storageObjectsLister"
  title       = "Storage Objects Lister"
  description = "Allows listing object names in a GCS bucket without reading or modifying object contents."
  permissions = ["storage.objects.list"]

  depends_on = [time_sleep.terraform_sa_role_admin_propagation]
}

resource "google_billing_account_iam_member" "terraform_sa_billing_admin" {
  billing_account_id = var.billing_account
  role               = "roles/billing.admin"
  member             = "serviceAccount:${module.bootstrap.terraform_sa_email}"
}

resource "google_service_account_iam_member" "terraform_sa_self_user" {
  service_account_id = module.bootstrap.terraform_sa_name
  role               = "roles/iam.serviceAccountUser"
  member             = "serviceAccount:${module.bootstrap.terraform_sa_email}"
}

resource "google_service_account_iam_member" "terraform_sa_self_token_creator" {
  service_account_id = module.bootstrap.terraform_sa_name
  role               = "roles/iam.serviceAccountTokenCreator"
  member             = "serviceAccount:${module.bootstrap.terraform_sa_email}"
}

resource "google_project_iam_member" "org_admins_seed_cicd" {
  for_each = toset([
    "roles/cloudbuild.builds.approver",
    "roles/cloudbuild.builds.viewer",
    "roles/logging.viewer",
  ])

  project = module.bootstrap.seed_project_id
  role    = each.value
  member  = "group:${var.group_org_admins}"
}

resource "google_secret_manager_secret" "cloudbuild_github" {
  provider = google.user_project_override
  for_each = toset([
    "cloudbuild-github-token",
    "cloudbuild-github-installation-id",
  ])

  project   = module.bootstrap.seed_project_id
  secret_id = each.value

  replication {
    user_managed {
      replicas {
        location = var.default_region
      }
    }
  }

  depends_on = [module.bootstrap]
}

resource "google_storage_bucket" "homelab_tfstate" {
  name                        = "${module.bootstrap.seed_project_id}-homelab-tfstate"
  project                     = module.bootstrap.seed_project_id
  location                    = var.default_region
  uniform_bucket_level_access = true
  public_access_prevention    = "enforced"
  force_destroy               = false

  versioning {
    enabled = true
  }

  depends_on = [google_project_iam_member.terraform_sa_seed_cicd]
}

resource "google_storage_bucket_iam_member" "homelab_tfstate_org_admins" {
  bucket = google_storage_bucket.homelab_tfstate.name
  role   = "roles/storage.objectUser"
  member = "group:${var.group_org_admins}"
}
