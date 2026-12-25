terraform {
  required_version = ">= 1.6"

  required_providers {
    google = {
      source  = "hashicorp/google"
      version = "~> 8.0"
    }
  }
}

provider "google" {
  region                = local.bootstrap.default_region
  billing_project       = local.bootstrap.seed_project_id
  user_project_override = true
}
