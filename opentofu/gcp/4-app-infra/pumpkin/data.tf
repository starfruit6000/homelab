data "terraform_remote_state" "projects" {
  backend = "gcs"
  config = {
    bucket = "cft-tfstate-f383"
    prefix = "3-projects"
  }
}
