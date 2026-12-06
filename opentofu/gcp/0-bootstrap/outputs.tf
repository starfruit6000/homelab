output "org_id" {
  value = data.google_organization.this.org_id
}

output "org_name" {
  value = data.google_organization.this.name
}

output "billing_account_id" {
  value = data.google_billing_account.this.id
}

output "billing_currency_code" {
  value = data.google_billing_account.this.currency_code
}

output "state_bucket" {
  value = google_storage_bucket.this.name
}

output "state_project_id" {
  value = google_project.state.project_id
}

output "common_folder_id" {
  value = google_folder.common.folder_id
}

output "common_folder_name" {
  value = google_folder.common.name
}

output "quota_project_id" {
  description = "Quota/billing project ID to configure in CLOUDSDK_BILLING_QUOTA_PROJECT for gorgonzola5000x@gmail.com."
  value       = google_project.platform_cicd.project_id
}

output "platform_cicd_project_id" {
  description = "Dedicated platform-cicd project ID in common/ hosting Cloud Build triggers and deployer SAs."
  value       = google_project.platform_cicd.project_id
}

output "readonly_user" {
  value = var.readonly_user
}

output "admin_user" {
  value = var.admin_user
}

output "cicd_service_accounts" {
  value = {
    tofu_plan       = google_service_account.tofu_plan.email
    tofu_apply_prod = google_service_account.tofu_apply_prod.email
    tofu_apply_org  = google_service_account.tofu_apply_org.email
  }
}

output "tfplans_bucket" {
  description = "Write-once GCS bucket storing immutable tfplan artifacts between Plan and Apply."
  value       = "gs://${google_storage_bucket.tfplans.name}"
}

output "pending_approvals_subscription" {
  description = "Pub/Sub subscription receiving PENDING Cloud Build approval events."
  value       = google_pubsub_subscription.pending_approvals.id
}
