data "terraform_remote_state" "bootstrap" {
  backend = "gcs"
  config = {
    bucket = "cft-tfstate-f383"
    prefix = "0-bootstrap"
  }
}
