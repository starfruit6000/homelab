terraform {
  required_version = ">= 1.6"

  required_providers {
    google = {
      source  = "hashicorp/google"
      version = "~> 8.0"
    }
    time = {
      source  = "hashicorp/time"
      version = ">= 0.5.0"
    }
  }
}

provider "google" {
  region = var.default_region
}

provider "google" {
  alias                 = "user_project_override"
  region                = var.default_region
  user_project_override = true
}
