data "terraform_remote_state" "bootstrap" {
  backend = "gcs"
  config = {
    bucket = "cft-tfstate-f383"
    prefix = "0-bootstrap"
  }
}

data "terraform_remote_state" "org" {
  backend = "gcs"
  config = {
    bucket = "cft-tfstate-f383"
    prefix = "2-org"
  }
}
