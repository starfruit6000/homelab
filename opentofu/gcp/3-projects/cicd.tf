resource "google_project_iam_member" "deployer_project_roles" {
  for_each = local.deployer_project_roles

  project = module.projects[each.value.project_key].project_id
  role    = each.value.role
  member  = "serviceAccount:${module.projects[each.value.project_key].service_account_email}"
}

resource "google_project_iam_member" "deployer_seed_roles" {
  for_each = local.deployer_seed_roles

  project = local.bootstrap.seed_project_id
  role    = each.value.role
  member  = "serviceAccount:${module.projects[each.value.project_key].service_account_email}"
}

resource "google_service_account_iam_member" "cloudbuild_agent_token_creator" {
  for_each = local.projects

  service_account_id = module.projects[each.key].service_account_name
  role               = "roles/iam.serviceAccountTokenCreator"
  member             = local.cloudbuild_service_agent
}

resource "google_service_account_iam_member" "cloudbuild_agent_sa_user" {
  for_each = local.projects

  service_account_id = module.projects[each.key].service_account_name
  role               = "roles/iam.serviceAccountUser"
  member             = local.cloudbuild_service_agent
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

  bucket = local.cicd.tfplans_bucket
  role   = "roles/storage.objectAdmin"
  member = "serviceAccount:${module.projects[each.key].service_account_email}"

  condition {
    title       = "app-infra-${each.key}-tfplans"
    description = "Restrict ${each.key} deployer SA to its own 4-app-infra-${each.key} tfplans prefix."
    expression  = "resource.name.startsWith(\"projects/_/buckets/${local.cicd.tfplans_bucket}/objects/4-app-infra-${each.key}/\")"
  }
}

resource "google_cloudbuild_trigger" "plan_pr" {
  for_each = local.projects

  project         = local.bootstrap.seed_project_id
  location        = local.bootstrap.default_region
  name            = "tofu-plan-pr-4-app-infra-${each.key}"
  description     = "OpenTofu PR plan for opentofu/gcp/4-app-infra/${each.key}."
  service_account = module.projects[each.key].service_account_name
  filename        = "cloudbuild/opentofu-plan.yaml"
  included_files  = ["opentofu/gcp/4-app-infra/${each.key}/**", "opentofu/gcp/4-app-infra/modules/**"]

  repository_event_config {
    repository = local.repo_id
    pull_request {
      branch          = "^main$"
      comment_control = "COMMENTS_ENABLED_FOR_EXTERNAL_CONTRIBUTORS_ONLY"
    }
  }

  substitutions = {
    _WORKDIR       = "opentofu/gcp/4-app-infra/${each.key}"
    _STAGE         = "4-app-infra-${each.key}"
    _PLAN_BUCKET   = local.cicd.tfplans_bucket
    _APPLY_TRIGGER = ""
  }

  depends_on = [
    google_service_account_iam_member.cloudbuild_agent_token_creator,
    google_service_account_iam_member.cloudbuild_agent_sa_user,
    google_service_account_iam_member.org_terraform_sa_user,
  ]
}

resource "google_cloudbuild_trigger" "plan_main" {
  for_each = local.projects

  project         = local.bootstrap.seed_project_id
  location        = local.bootstrap.default_region
  name            = "tofu-plan-main-4-app-infra-${each.key}"
  description     = "OpenTofu main plan and approval handoff for opentofu/gcp/4-app-infra/${each.key}."
  service_account = module.projects[each.key].service_account_name
  filename        = "cloudbuild/opentofu-plan.yaml"
  included_files  = ["opentofu/gcp/4-app-infra/${each.key}/**", "opentofu/gcp/4-app-infra/modules/**"]

  repository_event_config {
    repository = local.repo_id
    push {
      branch = "^main$"
    }
  }

  substitutions = {
    _WORKDIR       = "opentofu/gcp/4-app-infra/${each.key}"
    _STAGE         = "4-app-infra-${each.key}"
    _PLAN_BUCKET   = local.cicd.tfplans_bucket
    _APPLY_TRIGGER = google_cloudbuild_trigger.apply[each.key].name
  }

  depends_on = [
    google_service_account_iam_member.cloudbuild_agent_token_creator,
    google_service_account_iam_member.cloudbuild_agent_sa_user,
    google_service_account_iam_member.org_terraform_sa_user,
  ]
}

resource "google_cloudbuild_trigger" "apply" {
  for_each = local.projects

  project         = local.bootstrap.seed_project_id
  location        = local.bootstrap.default_region
  name            = "tofu-apply-4-app-infra-${each.key}"
  description     = "Approval-gated OpenTofu apply for opentofu/gcp/4-app-infra/${each.key}."
  service_account = module.projects[each.key].service_account_name

  source_to_build {
    repository = local.repo_id
    ref        = "refs/heads/main"
    repo_type  = "GITHUB"
  }

  git_file_source {
    path       = "cloudbuild/opentofu-apply.yaml"
    repository = local.repo_id
    revision   = "refs/heads/main"
    repo_type  = "GITHUB"
  }

  approval_config {
    approval_required = true
  }

  substitutions = {
    _WORKDIR     = "opentofu/gcp/4-app-infra/${each.key}"
    _PLAN_BUCKET = local.cicd.tfplans_bucket
    _PLAN_PREFIX = ""
    _PLAN_SHA256 = ""
  }

  depends_on = [
    google_service_account_iam_member.cloudbuild_agent_token_creator,
    google_service_account_iam_member.cloudbuild_agent_sa_user,
    google_service_account_iam_member.org_terraform_sa_user,
  ]
}
