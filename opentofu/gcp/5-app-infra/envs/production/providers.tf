terraform {
  backend "gcs" {
    bucket = "state-fb107052ecea5c81"
    prefix = "5-app-infra/production"
  }
  required_providers {
    google = {
      source  = "hashicorp/google"
      version = "~> 8.0"
    }
  }

  required_version = ">= 1.16.0"
}

provider "google" {
  project               = local.project_id
  region                = var.region
  billing_project       = local.project_id
  user_project_override = true
}
