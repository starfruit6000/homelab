output "seed_project_id" {
  value = module.bootstrap.seed_project_id
}

output "state_bucket" {
  value = module.bootstrap.gcs_bucket_tfstate
}

output "terraform_sa_email" {
  value = module.bootstrap.terraform_sa_email
}

output "default_region" {
  value = var.default_region
}
