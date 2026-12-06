# Stage 5: Development Application Infrastructure (placeholder — 0 resources).
terraform {
  backend "gcs" {
    bucket = "state-fb107052ecea5c81"
    prefix = "5-app-infra/development"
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
  region                = "europe-west3"
  billing_project       = "state-986ecc0fd7e6ac68"
  user_project_override = true
}
