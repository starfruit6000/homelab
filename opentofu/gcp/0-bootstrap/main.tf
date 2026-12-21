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
    "iam.googleapis.com",
    "logging.googleapis.com",
    "monitoring.googleapis.com",
    "orgpolicy.googleapis.com",
    "secretmanager.googleapis.com",
    "serviceusage.googleapis.com",
    "storage.googleapis.com",
  ]
}

resource "google_project_iam_member" "terraform_sa_seed_cicd" {
  for_each = toset([
    "roles/cloudbuild.connectionAdmin",
    "roles/secretmanager.admin",
  ])

  project = module.bootstrap.seed_project_id
  role    = each.value
  member  = "serviceAccount:${module.bootstrap.terraform_sa_email}"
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
