data "google_project" "this" {
  project_id = var.project_id
}

data "google_service_account" "tofu_plan" {
  project    = var.project_id
  account_id = "tofu-plan"
}

data "google_service_account" "tofu_apply_prod" {
  project    = var.project_id
  account_id = "tofu-apply-prod"
}

data "google_service_account" "tofu_apply_org" {
  project    = var.project_id
  account_id = "tofu-apply-org"
}
