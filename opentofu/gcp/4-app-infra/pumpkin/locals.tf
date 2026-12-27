locals {
  project        = data.terraform_remote_state.projects.outputs.projects["pumpkin"]
  default_region = "europe-west10"
}
