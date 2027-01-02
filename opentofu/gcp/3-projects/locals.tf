locals {
  bootstrap = data.terraform_remote_state.bootstrap.outputs
  org       = data.terraform_remote_state.org.outputs

  gcp_dns_domain = "gcp.michalek.sh"

  project_dns_subdomains = {
    "pumpkin" = "mc.${local.gcp_dns_domain}"
  }

  projects = {
    "velero-prod" = {
      folder          = "production"
      deletion_policy = "PREVENT"
      activate_apis = [
        "cloudbuild.googleapis.com",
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
        "cloudbuild.googleapis.com",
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
    "pumpkin" = {
      folder          = "production"
      deletion_policy = "PREVENT"
      activate_apis = [
        "artifactregistry.googleapis.com",
        "cloudbuild.googleapis.com",
        "cloudfunctions.googleapis.com",
        "cloudresourcemanager.googleapis.com",
        "compute.googleapis.com",
        "container.googleapis.com",
        "eventarc.googleapis.com",
        "firestore.googleapis.com",
        "iam.googleapis.com",
        "iamcredentials.googleapis.com",
        "logging.googleapis.com",
        "monitoring.googleapis.com",
        "pubsub.googleapis.com",
        "run.googleapis.com",
        "secretmanager.googleapis.com",
        "storage.googleapis.com",
        "sts.googleapis.com",
        "workflowexecutions.googleapis.com",
        "workflows.googleapis.com",
      ]
      deployer_roles = [
        "roles/artifactregistry.admin",
        "roles/cloudfunctions.admin",
        "roles/compute.networkAdmin",
        "roles/compute.securityAdmin",
        "roles/container.admin",
        "roles/datastore.owner",
        "roles/eventarc.admin",
        "roles/iam.serviceAccountAdmin",
        "roles/iam.serviceAccountUser",
        "roles/logging.configWriter",
        "roles/pubsub.admin",
        "roles/resourcemanager.projectIamAdmin",
        "roles/run.admin",
        "roles/secretmanager.admin",
        "roles/storage.admin",
        "roles/workflows.admin",
      ]
    }
  }

  deployer_project_roles = merge([
    for project_key, cfg in local.projects : {
      for role in concat(cfg.deployer_roles, [
        "roles/cloudbuild.builds.editor",
        "roles/logging.logWriter",
        ]) : "${project_key}/${role}" => {
        project_key = project_key
        role        = role
      }
    }
  ]...)

  org_admins_project_cicd = merge([
    for project_key in keys(local.projects) : {
      for role in [
        "roles/cloudbuild.builds.approver",
        "roles/cloudbuild.builds.editor",
        "roles/cloudbuild.builds.viewer",
        "roles/cloudbuild.connectionViewer",
        "roles/logging.viewer",
        ] : "${project_key}/${role}" => {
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
