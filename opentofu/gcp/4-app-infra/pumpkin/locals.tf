locals {
  default_region = data.terraform_remote_state.projects.outputs.default_region
  project        = data.terraform_remote_state.projects.outputs.projects["pumpkin"]

  manager_image = (
    var.manager_image != ""
    ? var.manager_image
    : "${local.default_region}-docker.pkg.dev/${local.project.project_id}/${google_artifact_registry_repository.ghcr.repository_id}/starfruit6000/homelab/pumpkin-manager:${var.manager_image_tag}"
  )

  scheduler_oidc_audience = "https://pumpkin-manager.${local.project.project_id}.internal/cleanup"
}
