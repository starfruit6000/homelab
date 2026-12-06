# Cloud Build CI/CD infrastructure inside common/state (matching upstream 0-bootstrap/cb.tf,
# consolidated into the single seed project to stay within the 5-project billing quota).
# - Always creates the write-once tfplans GCS bucket and PENDING-approval Pub/Sub hook.
# - Creates GitHub v2 repo + strict Plan -> Approval -> Apply triggers once enable_cloudbuild_triggers = true.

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

# Built-in `cloud-builds` Pub/Sub topic + filtered subscription for PENDING approvals (phone notifier hook).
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

# =============================================================================
# Optional GitHub v2 Connection & Strict Plan -> Approval -> Apply Triggers
# =============================================================================

resource "google_cloudbuildv2_connection" "github" {
  count = var.enable_cloudbuild_triggers ? 1 : 0

  project  = google_project.state.project_id
  location = var.cicd_region
  name     = "homelab-github"

  github_config {
    app_installation_id = var.github_app_installation_id
    authorizer_credential {
      oauth_token_secret_version = var.github_oauth_token_secret_version
    }
  }

  depends_on = [google_project_service.services["cloudbuild.googleapis.com"]]
}

resource "google_cloudbuildv2_repository" "homelab" {
  count = var.enable_cloudbuild_triggers ? 1 : 0

  project           = google_project.state.project_id
  location          = var.cicd_region
  name              = "starfruit6000-homelab"
  parent_connection = google_cloudbuildv2_connection.github[0].name
  remote_uri        = var.github_repo_uri
}

locals {
  pumpkin_tf_var_args = join(" ", compact([
    var.pumpkin_project_id != "" ? "-var=project_id=${var.pumpkin_project_id}" : "",
    var.pumpkin_world_source_bucket != "" ? "-var=world_source_bucket=${var.pumpkin_world_source_bucket}" : "",
  ]))

  base_stacks = {
    org = {
      workdir        = "opentofu/gcp/1-org/envs/shared"
      included_files = ["opentofu/gcp/1-org/**", "cloudbuild/opentofu-*.yaml"]
      apply_sa       = google_service_account.tofu_apply_org.id
      tf_var_args    = ""
    }
    env-dev = {
      workdir        = "opentofu/gcp/2-environments/envs/development"
      included_files = ["opentofu/gcp/2-environments/modules/**", "opentofu/gcp/2-environments/envs/development/**", "cloudbuild/opentofu-*.yaml"]
      apply_sa       = google_service_account.tofu_apply_org.id
      tf_var_args    = ""
    }
    env-test = {
      workdir        = "opentofu/gcp/2-environments/envs/testing"
      included_files = ["opentofu/gcp/2-environments/modules/**", "opentofu/gcp/2-environments/envs/testing/**", "cloudbuild/opentofu-*.yaml"]
      apply_sa       = google_service_account.tofu_apply_org.id
      tf_var_args    = ""
    }
    env-prod = {
      workdir        = "opentofu/gcp/2-environments/envs/production"
      included_files = ["opentofu/gcp/2-environments/modules/**", "opentofu/gcp/2-environments/envs/production/**", "cloudbuild/opentofu-*.yaml"]
      apply_sa       = google_service_account.tofu_apply_org.id
      tf_var_args    = ""
    }
    net-dev = {
      workdir        = "opentofu/gcp/3-networks-svpc/envs/development"
      included_files = ["opentofu/gcp/3-networks-svpc/envs/development/**", "cloudbuild/opentofu-*.yaml"]
      apply_sa       = google_service_account.tofu_apply_org.id
      tf_var_args    = ""
    }
    net-test = {
      workdir        = "opentofu/gcp/3-networks-svpc/envs/testing"
      included_files = ["opentofu/gcp/3-networks-svpc/envs/testing/**", "cloudbuild/opentofu-*.yaml"]
      apply_sa       = google_service_account.tofu_apply_org.id
      tf_var_args    = ""
    }
    net-prod = {
      workdir        = "opentofu/gcp/3-networks-svpc/envs/production"
      included_files = ["opentofu/gcp/3-networks-svpc/envs/production/**", "cloudbuild/opentofu-*.yaml"]
      apply_sa       = google_service_account.tofu_apply_org.id
      tf_var_args    = ""
    }
    proj-dev = {
      workdir        = "opentofu/gcp/4-projects/envs/development"
      included_files = ["opentofu/gcp/4-projects/envs/development/**", "cloudbuild/opentofu-*.yaml"]
      apply_sa       = google_service_account.tofu_apply_org.id
      tf_var_args    = ""
    }
    proj-test = {
      workdir        = "opentofu/gcp/4-projects/envs/testing"
      included_files = ["opentofu/gcp/4-projects/envs/testing/**", "cloudbuild/opentofu-*.yaml"]
      apply_sa       = google_service_account.tofu_apply_org.id
      tf_var_args    = ""
    }
    proj-prod = {
      workdir        = "opentofu/gcp/4-projects/envs/production"
      included_files = ["opentofu/gcp/4-projects/envs/production/**", "cloudbuild/opentofu-*.yaml"]
      apply_sa       = google_service_account.tofu_apply_org.id
      tf_var_args    = ""
    }
  }

  pumpkin_stack = var.pumpkin_project_id != "" ? {
    app-pumpkin = {
      workdir        = "opentofu/gcp/5-app-infra/envs/production/gcp-pumpkin"
      included_files = ["opentofu/gcp/5-app-infra/envs/production/gcp-pumpkin/**", "cloudbuild/opentofu-*.yaml"]
      apply_sa       = google_service_account.tofu_apply_prod.id
      tf_var_args    = local.pumpkin_tf_var_args
    }
  } : {}

  cicd_stacks = var.enable_cloudbuild_triggers ? merge(local.base_stacks, local.pumpkin_stack) : {}
}

resource "google_cloudbuild_trigger" "tofu_plan_pr" {
  for_each = local.cicd_stacks

  project         = google_project.state.project_id
  location        = var.cicd_region
  name            = "tofu-plan-${each.key}-pr"
  description     = "Read-only OpenTofu plan on PRs touching ${each.value.workdir}."
  service_account = google_service_account.tofu_plan.id
  filename        = "cloudbuild/opentofu-plan.yaml"
  included_files  = each.value.included_files

  repository_event_config {
    repository = google_cloudbuildv2_repository.homelab[0].id
    pull_request {
      branch          = "^main$"
      comment_control = "COMMENTS_ENABLED_FOR_EXTERNAL_CONTRIBUTORS_ONLY"
    }
  }

  substitutions = {
    _WORKDIR       = each.value.workdir
    _ENV           = each.key
    _PLAN_BUCKET   = google_storage_bucket.tfplans.name
    _APPLY_TRIGGER = ""
    _TF_VAR_ARGS   = each.value.tf_var_args
  }
}

resource "google_cloudbuild_trigger" "tofu_plan_main" {
  for_each = local.cicd_stacks

  project         = google_project.state.project_id
  location        = var.cicd_region
  name            = "tofu-plan-${each.key}"
  description     = "Read-only OpenTofu plan on main for ${each.value.workdir}; queues approval-gated apply if changes exist."
  service_account = google_service_account.tofu_plan.id
  filename        = "cloudbuild/opentofu-plan.yaml"
  included_files  = each.value.included_files

  repository_event_config {
    repository = google_cloudbuildv2_repository.homelab[0].id
    push {
      branch = "^main$"
    }
  }

  substitutions = {
    _WORKDIR       = each.value.workdir
    _ENV           = each.key
    _PLAN_BUCKET   = google_storage_bucket.tfplans.name
    _APPLY_TRIGGER = google_cloudbuild_trigger.tofu_apply[each.key].name
    _TF_VAR_ARGS   = each.value.tf_var_args
  }
}

resource "google_cloudbuild_trigger" "tofu_apply" {
  for_each = local.cicd_stacks

  project         = google_project.state.project_id
  location        = var.cicd_region
  name            = "tofu-apply-${each.key}"
  description     = "Approval-gated strict OpenTofu apply for ${each.value.workdir} (verifies immutable tfplan SHA256)."
  service_account = each.value.apply_sa

  approval_config {
    approval_required = true
  }

  source_to_build {
    repository = google_cloudbuildv2_repository.homelab[0].id
    repo_type  = "GITHUB"
    ref        = "refs/heads/main"
  }

  git_file_source {
    path       = "cloudbuild/opentofu-apply.yaml"
    repository = google_cloudbuildv2_repository.homelab[0].id
    repo_type  = "GITHUB"
    revision   = "refs/heads/main"
  }

  substitutions = {
    _WORKDIR     = each.value.workdir
    _PLAN_BUCKET = google_storage_bucket.tfplans.name
    _PLAN_PREFIX = ""
    _PLAN_SHA256 = ""
    _TF_VAR_ARGS = each.value.tf_var_args
  }
}
