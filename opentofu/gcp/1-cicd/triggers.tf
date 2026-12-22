module "tfplans_bucket" {
  source  = "terraform-google-modules/cloud-storage/google//modules/simple_bucket"
  version = "~> 12.0"

  name                     = "${local.bootstrap.seed_project_id}-tfplans"
  project_id               = local.bootstrap.seed_project_id
  location                 = local.bootstrap.default_region
  public_access_prevention = "enforced"
  versioning               = true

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
}

resource "google_cloudbuild_trigger" "plan_pr" {
  for_each = local.stages

  project         = local.bootstrap.seed_project_id
  location        = local.bootstrap.default_region
  name            = "tofu-plan-pr-${each.key}"
  description     = "OpenTofu PR plan for ${each.value}."
  service_account = local.bootstrap.terraform_sa_name
  filename        = "cloudbuild/opentofu-plan.yaml"
  included_files  = ["${each.value}/**"]

  repository_event_config {
    repository = local.repo_id
    pull_request {
      branch          = "^main$"
      comment_control = "COMMENTS_ENABLED_FOR_EXTERNAL_CONTRIBUTORS_ONLY"
    }
  }

  substitutions = {
    _WORKDIR       = each.value
    _STAGE         = each.key
    _PLAN_BUCKET   = module.tfplans_bucket.bucket.name
    _APPLY_TRIGGER = ""
  }
}

resource "google_cloudbuild_trigger" "plan_main" {
  for_each = local.stages

  project         = local.bootstrap.seed_project_id
  location        = local.bootstrap.default_region
  name            = "tofu-plan-main-${each.key}"
  description     = "OpenTofu main plan and approval handoff for ${each.value}."
  service_account = local.bootstrap.terraform_sa_name
  filename        = "cloudbuild/opentofu-plan.yaml"
  included_files  = ["${each.value}/**"]

  repository_event_config {
    repository = local.repo_id
    push {
      branch = "^main$"
    }
  }

  substitutions = {
    _WORKDIR       = each.value
    _STAGE         = each.key
    _PLAN_BUCKET   = module.tfplans_bucket.bucket.name
    _APPLY_TRIGGER = google_cloudbuild_trigger.apply[each.key].name
  }
}

resource "google_cloudbuild_trigger" "apply" {
  for_each = local.stages

  project         = local.bootstrap.seed_project_id
  location        = local.bootstrap.default_region
  name            = "tofu-apply-${each.key}"
  description     = "Approval-gated OpenTofu apply for ${each.value}."
  service_account = local.bootstrap.terraform_sa_name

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
    _WORKDIR     = each.value
    _PLAN_BUCKET = module.tfplans_bucket.bucket.name
    _PLAN_PREFIX = ""
    _PLAN_SHA256 = ""
  }
}
