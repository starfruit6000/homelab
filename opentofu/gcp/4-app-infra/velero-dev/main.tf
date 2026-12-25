locals {
  default_region = data.terraform_remote_state.projects.outputs.default_region
  project        = data.terraform_remote_state.projects.outputs.projects["velero-dev"]
}

module "velero" {
  source = "../modules/velero"

  project_id    = local.project.project_id
  location      = local.default_region
  primary       = "meddle-local"
  standby       = "animals-local"
  force_destroy = true
  clusters = {
    for name, cluster in jsondecode(file("${path.module}/clusters.json")) : name => {
      issuer_uri = cluster.issuer_uri
      jwks_json  = jsonencode(cluster.jwks)
    }
  }
}
