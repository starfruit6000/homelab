data "terraform_remote_state" "bootstrap" {
  backend = "gcs"
  config = {
    bucket = "cft-tfstate-f383"
    prefix = "0-bootstrap"
  }
}

data "terraform_remote_state" "cicd" {
  backend = "gcs"
  config = {
    bucket = "cft-tfstate-f383"
    prefix = "1-cicd"
  }
}

data "terraform_remote_state" "org" {
  backend = "gcs"
  config = {
    bucket = "cft-tfstate-f383"
    prefix = "2-org"
  }
}

data "google_project" "seed" {
  project_id = local.bootstrap.seed_project_id
}
