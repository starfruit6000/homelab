output "tfplans_bucket" {
  description = "Write-once GCS bucket storing immutable tfplan artifacts between Plan and Apply."
  value       = "gs://${google_storage_bucket.tfplans.name}"
}

output "pending_approvals_subscription" {
  description = "Pub/Sub subscription receiving PENDING Cloud Build approval events."
  value       = google_pubsub_subscription.pending_approvals.id
}

output "apply_triggers" {
  description = "Approval-gated Cloud Build apply triggers."
  value = {
    for env, trigger in google_cloudbuild_trigger.tofu_apply : env => trigger.name
  }
}
