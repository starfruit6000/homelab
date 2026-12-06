# Stage 4: Development Projects (placeholder — 0 projects until development workloads are added).
terraform {
  backend "gcs" {
    bucket = "state-fb107052ecea5c81"
    prefix = "4-projects/development"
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
  region                = "europe-west10"
  billing_project       = "state-986ecc0fd7e6ac68"
  user_project_override = true
}

output "project_ids" {
  value = {}
}
