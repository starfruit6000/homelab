terraform {
  backend "gcs" {
    bucket = "state-fb107052ecea5c81"
    prefix = "3-networks-svpc/production"
  }
  required_providers {
    google = {
      source  = "hashicorp/google"
      version = "~> 8.0"
    }
    random = {
      source  = "hashicorp/random"
      version = "~> 3.9"
    }
  }

  required_version = ">= 1.16.0"
}

provider "google" {
  region                = var.region
  billing_project       = var.billing_project
  user_project_override = true
}
