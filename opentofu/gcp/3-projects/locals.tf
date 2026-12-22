locals {
  bootstrap                = data.terraform_remote_state.bootstrap.outputs
  cicd                     = data.terraform_remote_state.cicd.outputs
  org                      = data.terraform_remote_state.org.outputs
  repo_id                  = local.cicd.repositories["homelab"].id
  cloudbuild_service_agent = "serviceAccount:service-${data.google_project.seed.number}@gcp-sa-cloudbuild.iam.gserviceaccount.com"

  projects = {
    "velero-prod" = {
      folder          = "production"
      deletion_policy = "PREVENT"
      activate_apis = [
        "iam.googleapis.com",
        "iamcredentials.googleapis.com",
        "storage.googleapis.com",
        "sts.googleapis.com",
      ]
      deployer_roles = [
        "roles/iam.serviceAccountAdmin",
        "roles/iam.workloadIdentityPoolAdmin",
        "roles/resourcemanager.projectIamAdmin",
        "roles/storage.admin",
      ]
    }
    "velero-dev" = {
      folder          = "development"
      deletion_policy = "DELETE"
      activate_apis = [
        "iam.googleapis.com",
        "iamcredentials.googleapis.com",
        "storage.googleapis.com",
        "sts.googleapis.com",
      ]
      deployer_roles = [
        "roles/iam.serviceAccountAdmin",
        "roles/iam.workloadIdentityPoolAdmin",
        "roles/resourcemanager.projectIamAdmin",
        "roles/storage.admin",
      ]
    }
  }

  deployer_project_roles = merge([
    for project_key, cfg in local.projects : {
      for role in cfg.deployer_roles : "${project_key}/${role}" => {
        project_key = project_key
        role        = role
      }
    }
  ]...)

  deployer_seed_roles = merge([
    for project_key in keys(local.projects) : {
      for role in ["roles/cloudbuild.builds.editor", "roles/logging.logWriter"] : "${project_key}/${role}" => {
        project_key = project_key
        role        = role
      }
    }
  ]...)

  deployer_admin_impersonation = merge([
    for project_key in keys(local.projects) : {
      for role in ["roles/iam.serviceAccountTokenCreator", "roles/iam.serviceAccountUser"] : "${project_key}/${role}" => {
        project_key = project_key
        role        = role
      }
    }
  ]...)
}
