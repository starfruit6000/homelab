locals {
  pumpkin_tf_var_args = join(" ", compact([
    "-var=project_id=${var.pumpkin_project_id}",
    var.pumpkin_world_source_bucket != "" ? "-var=world_source_bucket=${var.pumpkin_world_source_bucket}" : "",
  ]))

  stacks = {
    org = {
      workdir        = "opentofu/gcp/1-org"
      included_files = ["opentofu/gcp/1-org/**", "cloudbuild/opentofu-*.yaml"]
      apply_sa       = data.google_service_account.tofu_apply_org.id
      tf_var_args    = ""
    }
    networks = {
      workdir        = "opentofu/gcp/3-networks"
      included_files = ["opentofu/gcp/3-networks/**", "cloudbuild/opentofu-*.yaml"]
      apply_sa       = data.google_service_account.tofu_apply_org.id
      tf_var_args    = ""
    }
    projects = {
      workdir        = "opentofu/gcp/4-projects"
      included_files = ["opentofu/gcp/4-projects/**", "cloudbuild/opentofu-*.yaml"]
      apply_sa       = data.google_service_account.tofu_apply_org.id
      tf_var_args    = ""
    }
    prod = {
      workdir        = "opentofu/gcp/5-app-infra/production/gcp-pumpkin"
      included_files = ["opentofu/gcp/5-app-infra/production/gcp-pumpkin/**", "cloudbuild/opentofu-*.yaml"]
      apply_sa       = data.google_service_account.tofu_apply_prod.id
      tf_var_args    = local.pumpkin_tf_var_args
    }
  }
}

# =============================================================================
# Stage 1a: Pull Request Plan Triggers (Read-Only, No Apply Queued)
# =============================================================================

resource "google_cloudbuild_trigger" "tofu_plan_pr" {
  for_each = local.stacks

  project         = var.project_id
  location        = var.region
  name            = "tofu-plan-${each.key}-pr"
  description     = "Read-only OpenTofu plan on PRs touching ${each.value.workdir}."
  service_account = data.google_service_account.tofu_plan.id
  filename        = "cloudbuild/opentofu-plan.yaml"
  included_files  = each.value.included_files

  repository_event_config {
    repository = google_cloudbuildv2_repository.homelab.id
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

# =============================================================================
# Stage 1b: Main Branch Plan Triggers (Uploads Immutable tfplan -> Queues Apply)
# =============================================================================

resource "google_cloudbuild_trigger" "tofu_plan_main" {
  for_each = local.stacks

  project         = var.project_id
  location        = var.region
  name            = "tofu-plan-${each.key}"
  description     = "Automatic read-only OpenTofu plan on main for ${each.value.workdir}; queues approval-gated apply if changes exist."
  service_account = data.google_service_account.tofu_plan.id
  filename        = "cloudbuild/opentofu-plan.yaml"
  included_files  = each.value.included_files

  repository_event_config {
    repository = google_cloudbuildv2_repository.homelab.id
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

# =============================================================================
# Stage 2: Approval-Gated Strict Apply Triggers (Phone 2SV via gcp-admins)
# =============================================================================

resource "google_cloudbuild_trigger" "tofu_apply" {
  for_each = local.stacks

  project         = var.project_id
  location        = var.region
  name            = "tofu-apply-${each.key}"
  description     = "Approval-gated strict OpenTofu apply for ${each.value.workdir} (verifies immutable tfplan SHA256)."
  service_account = each.value.apply_sa

  approval_config {
    approval_required = true
  }

  source_to_build {
    repository = google_cloudbuildv2_repository.homelab.id
    repo_type  = "GITHUB"
    ref        = "refs/heads/main"
  }

  git_file_source {
    path       = "cloudbuild/opentofu-apply.yaml"
    repository = google_cloudbuildv2_repository.homelab.id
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
