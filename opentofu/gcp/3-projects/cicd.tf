resource "google_project_service_identity" "cloudbuild" {
  provider = google-beta
  for_each = local.projects

  project = module.projects[each.key].project_id
  service = "cloudbuild.googleapis.com"

  depends_on = [module.projects]
}

resource "google_project_service_identity" "pumpkin_eventarc" {
  provider = google-beta

  project = module.projects["pumpkin"].project_id
  service = "eventarc.googleapis.com"

  depends_on = [module.projects]
}

resource "google_project_iam_member" "pumpkin_eventarc_service_agent" {
  project = module.projects["pumpkin"].project_id
  role    = "roles/eventarc.serviceAgent"
  member  = "serviceAccount:${google_project_service_identity.pumpkin_eventarc.email}"
}

module "github" {
  source   = "terraform-google-modules/bootstrap/google//modules/cloudbuild_repo_connection"
  version  = "~> 13.1"
  for_each = local.projects

  project_id                 = module.projects[each.key].project_id
  location                   = local.bootstrap.default_region
  cloudbuild_connection_name = "github"

  connection_config = {
    connection_type         = "GITHUBv2"
    github_secret_id        = "projects/${local.bootstrap.seed_project_id}/secrets/cloudbuild-github-token"
    github_app_id_secret_id = "projects/${local.bootstrap.seed_project_id}/secrets/cloudbuild-github-installation-id"
  }

  cloud_build_repositories = {
    homelab = {
      repository_name = "homelab"
      repository_url  = "https://github.com/starfruit6000/homelab.git"
    }
  }

  depends_on = [google_project_service_identity.cloudbuild]
}

module "tfplans_bucket" {
  source   = "terraform-google-modules/cloud-storage/google//modules/simple_bucket"
  version  = "~> 12.0"
  for_each = local.projects

  name                     = "${module.projects[each.key].project_id}-tfplans"
  project_id               = module.projects[each.key].project_id
  location                 = local.bootstrap.default_region
  public_access_prevention = "enforced"
  versioning               = true
  force_destroy            = each.value.deletion_policy == "DELETE"

  lifecycle_rules = [
    {
      action = {
        type = "Delete"
      }
      condition = {
        age = 7
      }
    }
  ]

  depends_on = [module.projects]
}

resource "google_project_iam_member" "deployer_project_roles" {
  for_each = local.deployer_project_roles

  project = module.projects[each.value.project_key].project_id
  role    = each.value.role
  member  = "serviceAccount:${module.projects[each.value.project_key].service_account_email}"
}

resource "google_project_iam_member" "org_admins_project_cicd" {
  for_each = local.org_admins_project_cicd

  project = module.projects[each.value.project_key].project_id
  role    = each.value.role
  member  = "group:${local.bootstrap.group_org_admins}"
}

resource "google_service_account_iam_member" "org_terraform_sa_user" {
  for_each = local.projects

  service_account_id = module.projects[each.key].service_account_name
  role               = "roles/iam.serviceAccountUser"
  member             = "serviceAccount:${local.bootstrap.terraform_sa_email}"
}

resource "google_service_account_iam_member" "deployer_self_user" {
  for_each = local.projects

  service_account_id = module.projects[each.key].service_account_name
  role               = "roles/iam.serviceAccountUser"
  member             = "serviceAccount:${module.projects[each.key].service_account_email}"
}

resource "google_service_account_iam_member" "org_admins_impersonate" {
  for_each = local.deployer_admin_impersonation

  service_account_id = module.projects[each.value.project_key].service_account_name
  role               = each.value.role
  member             = "group:${local.bootstrap.group_org_admins}"
}

resource "google_storage_bucket_iam_member" "state_admin" {
  for_each = local.projects

  bucket = local.bootstrap.state_bucket
  role   = "roles/storage.objectAdmin"
  member = "serviceAccount:${module.projects[each.key].service_account_email}"

  condition {
    title       = "app-infra-${each.key}-state"
    description = "Restrict ${each.key} deployer SA to its own 4-app-infra/${each.key} state prefix."
    expression  = "resource.name.startsWith(\"projects/_/buckets/${local.bootstrap.state_bucket}/objects/4-app-infra/${each.key}/\")"
  }
}

resource "google_storage_bucket_iam_member" "state_lister" {
  for_each = local.projects

  bucket = local.bootstrap.state_bucket
  role   = local.bootstrap.state_bucket_lister_role
  member = "serviceAccount:${module.projects[each.key].service_account_email}"
}

resource "google_storage_bucket_iam_member" "state_projects_viewer" {
  for_each = local.projects

  bucket = local.bootstrap.state_bucket
  role   = "roles/storage.objectViewer"
  member = "serviceAccount:${module.projects[each.key].service_account_email}"

  condition {
    title       = "app-infra-${each.key}-read-3-projects"
    description = "Allow ${each.key} deployer SA to read 3-projects remote state."
    expression  = "resource.name.startsWith(\"projects/_/buckets/${local.bootstrap.state_bucket}/objects/3-projects/\")"
  }
}

resource "google_storage_bucket_iam_member" "tfplans_admin" {
  for_each = local.projects

  bucket = module.tfplans_bucket[each.key].bucket.name
  role   = "roles/storage.objectAdmin"
  member = "serviceAccount:${module.projects[each.key].service_account_email}"
}

resource "google_cloudbuild_trigger" "plan_pr" {
  for_each = local.projects

  project         = module.projects[each.key].project_id
  location        = local.bootstrap.default_region
  name            = "tofu-plan-pr-4-app-infra-${each.key}"
  description     = "OpenTofu PR plan for opentofu/gcp/4-app-infra/${each.key}."
  service_account = module.projects[each.key].service_account_name
  filename        = "cloudbuild/opentofu-plan.yaml"
  included_files  = ["opentofu/gcp/4-app-infra/${each.key}/**", "opentofu/gcp/4-app-infra/modules/**"]

  repository_event_config {
    repository = module.github[each.key].cloud_build_repositories_2nd_gen_repositories["homelab"].id
    pull_request {
      branch          = "^main$"
      comment_control = "COMMENTS_ENABLED_FOR_EXTERNAL_CONTRIBUTORS_ONLY"
    }
  }

  substitutions = {
    _WORKDIR       = "opentofu/gcp/4-app-infra/${each.key}"
    _STAGE         = "4-app-infra-${each.key}"
    _PLAN_BUCKET   = module.tfplans_bucket[each.key].bucket.name
    _APPLY_TRIGGER = ""
  }

  depends_on = [
    google_service_account_iam_member.org_terraform_sa_user,
  ]
}

resource "google_cloudbuild_trigger" "plan_main" {
  for_each = local.projects

  project         = module.projects[each.key].project_id
  location        = local.bootstrap.default_region
  name            = "tofu-plan-main-4-app-infra-${each.key}"
  description     = "OpenTofu main plan and approval handoff for opentofu/gcp/4-app-infra/${each.key}."
  service_account = module.projects[each.key].service_account_name
  filename        = "cloudbuild/opentofu-plan.yaml"
  included_files  = ["opentofu/gcp/4-app-infra/${each.key}/**", "opentofu/gcp/4-app-infra/modules/**"]

  repository_event_config {
    repository = module.github[each.key].cloud_build_repositories_2nd_gen_repositories["homelab"].id
    push {
      branch = "^main$"
    }
  }

  substitutions = {
    _WORKDIR       = "opentofu/gcp/4-app-infra/${each.key}"
    _STAGE         = "4-app-infra-${each.key}"
    _PLAN_BUCKET   = module.tfplans_bucket[each.key].bucket.name
    _APPLY_TRIGGER = google_cloudbuild_trigger.apply[each.key].name
  }

  depends_on = [
    google_service_account_iam_member.org_terraform_sa_user,
  ]
}

resource "google_cloudbuild_trigger" "apply" {
  for_each = local.projects

  project         = module.projects[each.key].project_id
  location        = local.bootstrap.default_region
  name            = "tofu-apply-4-app-infra-${each.key}"
  description     = "Approval-gated OpenTofu apply for opentofu/gcp/4-app-infra/${each.key}."
  service_account = module.projects[each.key].service_account_name

  source_to_build {
    repository = module.github[each.key].cloud_build_repositories_2nd_gen_repositories["homelab"].id
    ref        = "refs/heads/main"
    repo_type  = "GITHUB"
  }

  git_file_source {
    path       = "cloudbuild/opentofu-apply.yaml"
    repository = module.github[each.key].cloud_build_repositories_2nd_gen_repositories["homelab"].id
    revision   = "refs/heads/main"
    repo_type  = "GITHUB"
  }

  approval_config {
    approval_required = true
  }

  substitutions = {
    _WORKDIR     = "opentofu/gcp/4-app-infra/${each.key}"
    _PLAN_BUCKET = module.tfplans_bucket[each.key].bucket.name
    _PLAN_PREFIX = ""
    _PLAN_SHA256 = ""
  }

  depends_on = [
    google_service_account_iam_member.org_terraform_sa_user,
  ]
}
