# Stage 3: Development Shared VPC (placeholder — 0 resources until a development Shared VPC is needed).
terraform {
  backend "gcs" {
    bucket = "state-fb107052ecea5c81"
    prefix = "3-networks-svpc/development"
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
