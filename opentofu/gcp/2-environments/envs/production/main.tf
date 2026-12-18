terraform {
  backend "gcs" {
    bucket = "state-fb107052ecea5c81"
    prefix = "2-environments/production"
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

# Adopt existing production folder released from 1-org/envs/shared without recreation.
import {
  to = module.env.google_folder.env
  id = "folders/462497348767"
}

module "env" {
  source = "../../modules/env_baseline"

  env               = "production"
  org_name          = data.terraform_remote_state.bootstrap.outputs.org_name
  readonly_user     = data.terraform_remote_state.bootstrap.outputs.readonly_user
  admin_user        = data.terraform_remote_state.bootstrap.outputs.admin_user
  tofu_apply_org_sa = data.terraform_remote_state.bootstrap.outputs.cicd_service_accounts.tofu_apply_org
  tofu_plan_sa      = data.terraform_remote_state.bootstrap.outputs.cicd_service_accounts.tofu_plan
  tofu_apply_env_sa = data.terraform_remote_state.bootstrap.outputs.cicd_service_accounts.tofu_apply_prod
}

output "env_folder_id" {
  value = module.env.env_folder_id
}

output "env_folder_name" {
  value = module.env.env_folder_name
}
