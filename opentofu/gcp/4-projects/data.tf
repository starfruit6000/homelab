data "terraform_remote_state" "bootstrap" {
  backend = "gcs"
  config = {
    bucket = var.state_bucket
    prefix = var.bootstrap_state_prefix
  }
}

data "terraform_remote_state" "org" {
  backend = "gcs"
  config = {
    bucket = var.state_bucket
    prefix = var.org_state_prefix
  }
}

data "terraform_remote_state" "networks" {
  backend = "gcs"
  config = {
    bucket = var.state_bucket
    prefix = var.networks_state_prefix
  }
}

locals {
  billing_account  = data.terraform_remote_state.bootstrap.outputs.billing_account_id
  billing_currency = data.terraform_remote_state.bootstrap.outputs.billing_currency_code
  admin_user       = data.terraform_remote_state.bootstrap.outputs.admin_user
  tofu_apply_prod  = data.terraform_remote_state.bootstrap.outputs.cicd_service_accounts.tofu_apply_prod
  folder_ids       = data.terraform_remote_state.org.outputs.environment_folder_ids

  prod_host_project_id   = data.terraform_remote_state.networks.outputs.prod_host_project_id
  prod_gke_subnet_name   = data.terraform_remote_state.networks.outputs.prod_gke_subnet_name
  prod_gke_subnet_region = data.terraform_remote_state.networks.outputs.prod_gke_subnet_region
}
