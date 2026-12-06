data "terraform_remote_state" "bootstrap" {
  backend = "gcs"
  config = {
    bucket = var.state_bucket
    prefix = var.bootstrap_state_prefix
  }
}

locals {
  org_id           = data.terraform_remote_state.bootstrap.outputs.org_id
  org_name         = data.terraform_remote_state.bootstrap.outputs.org_name
  billing_account  = data.terraform_remote_state.bootstrap.outputs.billing_account_id
  billing_currency = data.terraform_remote_state.bootstrap.outputs.billing_currency_code
  readonly_member  = "user:${data.terraform_remote_state.bootstrap.outputs.readonly_user}"
  admin_member     = "user:${data.terraform_remote_state.bootstrap.outputs.admin_user}"
  cicd_sas         = data.terraform_remote_state.bootstrap.outputs.cicd_service_accounts
}
