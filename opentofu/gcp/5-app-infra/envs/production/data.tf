data "terraform_remote_state" "networks" {
  backend = "gcs"
  config = {
    bucket = var.state_bucket
    prefix = "3-networks-svpc/production"
  }
}

data "terraform_remote_state" "projects" {
  backend = "gcs"
  config = {
    bucket = var.state_bucket
    prefix = "4-projects/production"
  }
}

locals {
  project_id = data.terraform_remote_state.projects.outputs.project_ids["gcp-pumpkin"]
}

data "google_project" "this" {
  project_id = local.project_id
}
