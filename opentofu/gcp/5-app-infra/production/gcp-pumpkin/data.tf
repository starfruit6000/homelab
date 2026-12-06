data "google_project" "this" {
  project_id = var.project_id
}

data "terraform_remote_state" "networks" {
  backend = "gcs"
  config = {
    bucket = var.state_bucket
    prefix = var.networks_state_prefix
  }
}
