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
    random = {
      source  = "hashicorp/random"
      version = "~> 3.9"
    }
  }

  required_version = ">= 1.16.0"
}

provider "google" {
  region                = "europe-west10"
  billing_project       = "state-986ecc0fd7e6ac68"
  user_project_override = true
}

data "terraform_remote_state" "bootstrap" {
  backend = "gcs"
  config = {
    bucket = "state-fb107052ecea5c81"
    prefix = "state-fb107052ecea5c81"
  }
}

data "terraform_remote_state" "env_dev" {
  backend = "gcs"
  config = {
    bucket = "state-fb107052ecea5c81"
    prefix = "2-environments/development"
  }
}

locals {
  billing_account = data.terraform_remote_state.bootstrap.outputs.billing_account_id
  dev_folder_id   = data.terraform_remote_state.env_dev.outputs.env_folder_id
}

output "project_ids" {
  value = {
    homelab-dev = google_project.homelab.project_id
  }
}
