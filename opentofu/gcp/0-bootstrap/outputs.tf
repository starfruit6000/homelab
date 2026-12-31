output "org_id" {
  value = var.org_id
}

output "billing_account" {
  value = var.billing_account
}

output "group_org_admins" {
  value = var.group_org_admins
}

output "seed_project_id" {
  value = module.bootstrap.seed_project_id
}

output "state_bucket" {
  value = module.bootstrap.gcs_bucket_tfstate
}

output "terraform_sa_email" {
  value = module.bootstrap.terraform_sa_email
}

output "terraform_sa_name" {
  value = module.bootstrap.terraform_sa_name
}

output "default_region" {
  value = var.default_region
}

output "state_bucket_lister_role" {
  value = google_project_iam_custom_role.storage_objects_lister.name
}

output "homelab_state_bucket" {
  value = google_storage_bucket.homelab_tfstate.name
}
