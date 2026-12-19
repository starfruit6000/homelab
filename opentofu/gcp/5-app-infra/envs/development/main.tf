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

data "terraform_remote_state" "projects" {
  backend = "gcs"
  config = {
    bucket = "state-fb107052ecea5c81"
    prefix = "4-projects/development"
  }
}
