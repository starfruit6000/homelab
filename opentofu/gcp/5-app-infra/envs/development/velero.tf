locals {
  velero_project_id = data.terraform_remote_state.projects.outputs.project_ids["homelab-dev"]
}

provider "google" {
  alias                 = "velero"
  project               = local.velero_project_id
  region                = "europe-west10"
  billing_project       = local.velero_project_id
  user_project_override = true
}

module "velero" {
  source    = "../../modules/velero-gcs"
  providers = { google = google.velero }

  project_id = local.velero_project_id
  primary    = "meddle-local"
  standby    = "animals-local"
  clusters = {
    for name, cluster in jsondecode(file("${path.module}/velero-clusters.json")) : name => {
      issuer_uri = cluster.issuer_uri
      jwks_json  = jsonencode(cluster.jwks)
    }
  }
}

output "velero_project_id" {
  value = local.velero_project_id
}

output "velero_bucket" {
  value = module.velero.bucket
}

output "velero_identities" {
  value = module.velero.identities
}
