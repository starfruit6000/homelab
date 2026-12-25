locals {
  bootstrap = data.terraform_remote_state.bootstrap.outputs
  repo_id   = module.github.cloud_build_repositories_2nd_gen_repositories["homelab"].id
  stages = {
    "0-bootstrap" = "opentofu/gcp/0-bootstrap"
    "1-cicd"      = "opentofu/gcp/1-cicd"
    "2-org"       = "opentofu/gcp/2-org"
    "3-projects"  = "opentofu/gcp/3-projects"
  }
}

