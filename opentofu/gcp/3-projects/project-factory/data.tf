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

locals {
  billing_account  = data.terraform_remote_state.bootstrap.outputs.billing_account_id
  billing_currency = data.terraform_remote_state.bootstrap.outputs.billing_currency_code
  folder_ids       = data.terraform_remote_state.org.outputs.environment_folder_ids
}
