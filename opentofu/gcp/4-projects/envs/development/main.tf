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

# Adopt existing development projects released from 0-bootstrap and move into development/ in-place.
import {
  to = google_project.existing["gcp-lab"]
  id = "gcp-lab-fa5b17f750b4da0a"
}

import {
  to = google_project.existing["gcp-lab-pl"]
  id = "gcp-lab-pl-fed059c83c5b8ef0"
}

locals {
  existing_projects = {
    gcp-lab    = "gcp-lab-fa5b17f750b4da0a"
    gcp-lab-pl = "gcp-lab-pl-fed059c83c5b8ef0"
  }
}

resource "google_project" "existing" {
  for_each = local.existing_projects

  name            = each.key
  project_id      = each.value
  folder_id       = data.terraform_remote_state.env_dev.outputs.env_folder_id
  billing_account = data.terraform_remote_state.bootstrap.outputs.billing_account_id
  deletion_policy = "DELETE"
}

output "project_ids" {
  value = { for name, p in google_project.existing : name => p.project_id }
}
