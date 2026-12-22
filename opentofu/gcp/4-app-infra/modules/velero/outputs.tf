output "bucket" {
  value = module.bucket.bucket.name
}

output "identities" {
  value = {
    for k, sa in google_service_account.velero : k => {
      service_account_email      = sa.email
      workload_identity_pool     = google_iam_workload_identity_pool.velero[k].name
      workload_identity_provider = try(google_iam_workload_identity_pool_provider.rke2[k].name, null)
    }
  }
}
