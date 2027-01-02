terraform {
  required_version = ">= 1.6"

  required_providers {
    google = {
      source  = "hashicorp/google"
      version = "~> 8.0"
    }
    google-beta = {
      source  = "hashicorp/google-beta"
      version = "~> 8.0"
    }
    time = {
      source  = "hashicorp/time"
      version = ">= 0.5.0"
    }
  }
}

provider "google" {
  region                = local.bootstrap.default_region
  billing_project       = local.bootstrap.seed_project_id
  user_project_override = true
}

provider "google-beta" {
  region                = local.bootstrap.default_region
  billing_project       = local.bootstrap.seed_project_id
  user_project_override = true
}

data "google_service_account_access_token" "siteverification" {
  target_service_account = local.bootstrap.terraform_sa_email
  scopes = [
    "https://www.googleapis.com/auth/cloud-platform",
    "https://www.googleapis.com/auth/siteverification",
  ]
}

provider "google" {
  alias                 = "siteverification"
  region                = local.bootstrap.default_region
  billing_project       = local.bootstrap.seed_project_id
  user_project_override = true
  access_token          = data.google_service_account_access_token.siteverification.access_token
}
