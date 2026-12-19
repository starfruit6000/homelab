terraform {
  backend "gcs" {
    bucket = "state-fb107052ecea5c81"
    prefix = "4-projects/production"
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

variable "billing_project" {
  type    = string
  default = "state-986ecc0fd7e6ac68"
}

variable "region" {
  type    = string
  default = "europe-west3"
}

variable "pumpkin_monthly_budget_amount" {
  description = "Monthly billing budget amount for gcp-pumpkin (in the billing account's native currency)."
  type        = number
  default     = 50
}

data "terraform_remote_state" "bootstrap" {
  backend = "gcs"
  config = {
    bucket = "state-fb107052ecea5c81"
    prefix = "state-fb107052ecea5c81"
  }
}

data "terraform_remote_state" "env_prod" {
  backend = "gcs"
  config = {
    bucket = "state-fb107052ecea5c81"
    prefix = "2-environments/production"
  }
}

data "terraform_remote_state" "networks_prod" {
  backend = "gcs"
  config = {
    bucket = "state-fb107052ecea5c81"
    prefix = "3-networks-svpc/production"
  }
}

locals {
  billing_account        = data.terraform_remote_state.bootstrap.outputs.billing_account_id
  billing_currency       = data.terraform_remote_state.bootstrap.outputs.billing_currency_code
  admin_user             = data.terraform_remote_state.bootstrap.outputs.admin_user
  tofu_apply_prod        = data.terraform_remote_state.bootstrap.outputs.cicd_service_accounts.tofu_apply_prod
  prod_folder_id         = data.terraform_remote_state.env_prod.outputs.env_folder_id
  prod_host_project_id   = data.terraform_remote_state.networks_prod.outputs.prod_host_project_id
  prod_gke_subnet_name   = data.terraform_remote_state.networks_prod.outputs.prod_gke_subnet_name
  prod_gke_subnet_region = data.terraform_remote_state.networks_prod.outputs.prod_gke_subnet_region
}

resource "random_id" "gcp_pumpkin" {
  byte_length = 8
}

resource "google_project" "gcp_pumpkin" {
  name            = "gcp-pumpkin"
  project_id      = "gcp-pumpkin-${random_id.gcp_pumpkin.hex}"
  folder_id       = local.prod_folder_id
  billing_account = local.billing_account
  deletion_policy = "DELETE"
}

# Enable base APIs here so the GKE Service Agent exists for Shared VPC IAM
# and 5-app-infra can use this project as its own quota/billing project.
resource "google_project_service" "pumpkin_base_apis" {
  for_each = toset([
    "cloudresourcemanager.googleapis.com",
    "compute.googleapis.com",
    "container.googleapis.com",
    "serviceusage.googleapis.com",
  ])

  project = google_project.gcp_pumpkin.project_id
  service = each.value
}

# Attach gcp-pumpkin as a Shared VPC Service Project to net-prod.
resource "google_compute_shared_vpc_service_project" "pumpkin" {
  host_project    = local.prod_host_project_id
  service_project = google_project.gcp_pumpkin.project_id

  depends_on = [google_project_service.pumpkin_base_apis["compute.googleapis.com"]]
}

locals {
  pumpkin_gke_sa       = "serviceAccount:service-${google_project.gcp_pumpkin.number}@container-engine-robot.iam.gserviceaccount.com"
  pumpkin_cloud_api_sa = "serviceAccount:${google_project.gcp_pumpkin.number}@cloudservices.gserviceaccount.com"
}

resource "google_project_iam_member" "pumpkin_gke_host_agent_user" {
  project = local.prod_host_project_id
  role    = "roles/container.hostServiceAgentUser"
  member  = local.pumpkin_gke_sa

  depends_on = [
    google_compute_shared_vpc_service_project.pumpkin,
    google_project_service.pumpkin_base_apis["container.googleapis.com"],
  ]
}

resource "google_project_iam_member" "pumpkin_gke_security_admin" {
  project = local.prod_host_project_id
  role    = "roles/compute.securityAdmin"
  member  = local.pumpkin_gke_sa

  depends_on = [
    google_compute_shared_vpc_service_project.pumpkin,
    google_project_service.pumpkin_base_apis["container.googleapis.com"],
  ]
}

resource "google_compute_subnetwork_iam_member" "pumpkin_subnet_users" {
  for_each = {
    gke_robot       = local.pumpkin_gke_sa
    cloud_apis      = local.pumpkin_cloud_api_sa
    tofu_apply_prod = "serviceAccount:${local.tofu_apply_prod}"
    admin_user      = "user:${local.admin_user}"
  }

  project    = local.prod_host_project_id
  region     = local.prod_gke_subnet_region
  subnetwork = local.prod_gke_subnet_name
  role       = "roles/compute.networkUser"
  member     = each.value

  depends_on = [
    google_compute_shared_vpc_service_project.pumpkin,
    google_project_service.pumpkin_base_apis["container.googleapis.com"],
  ]
}

resource "google_billing_budget" "pumpkin_monthly" {
  billing_account = local.billing_account
  display_name    = "gcp-pumpkin-monthly-budget"

  budget_filter {
    projects               = ["projects/${google_project.gcp_pumpkin.number}"]
    credit_types_treatment = "INCLUDE_ALL_CREDITS"
  }

  amount {
    specified_amount {
      currency_code = local.billing_currency
      units         = tostring(var.pumpkin_monthly_budget_amount)
    }
  }

  threshold_rules {
    threshold_percent = 0.50
    spend_basis       = "CURRENT_SPEND"
  }

  threshold_rules {
    threshold_percent = 0.90
    spend_basis       = "CURRENT_SPEND"
  }

  threshold_rules {
    threshold_percent = 1.00
    spend_basis       = "CURRENT_SPEND"
  }

  threshold_rules {
    threshold_percent = 1.00
    spend_basis       = "FORECASTED_SPEND"
  }
}

output "project_ids" {
  value = {
    gcp-pumpkin  = google_project.gcp_pumpkin.project_id
    homelab-prod = google_project.homelab.project_id
  }
}
