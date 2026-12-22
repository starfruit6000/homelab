terraform {
  backend "gcs" {
    bucket = "cft-tfstate-f383"
    prefix = "1-cicd"
  }
}
