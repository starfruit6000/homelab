terraform {
  backend "gcs" {
    bucket = "cft-tfstate-f383"
    prefix = "3-projects"
  }
}
