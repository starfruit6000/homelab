terraform {
  backend "gcs" {
    bucket = "cft-tfstate-f383"
    prefix = "4-app-infra/velero-prod"
  }
}
