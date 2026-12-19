# The same subject is valid in both clusters. Separate pools keep it distinct
# in IAM, even if the RKE2 issuers also have the same internal URL.
resource "google_iam_workload_identity_pool" "velero" {
  for_each = local.bucket_roles

  project                   = var.project_id
  workload_identity_pool_id = "velero-${each.key}"

  depends_on = [google_project_service.velero]
}

resource "google_iam_workload_identity_pool_provider" "rke2" {
  for_each = var.clusters

  project                            = var.project_id
  workload_identity_pool_id          = google_iam_workload_identity_pool.velero[each.key].workload_identity_pool_id
  workload_identity_pool_provider_id = "rke2"
  attribute_mapping                  = { "google.subject" = "assertion.sub" }
  attribute_condition                = "assertion.sub == '${local.subject}'"

  # The default audience is this provider's canonical URL.
  oidc {
    issuer_uri = each.value.issuer_uri
    jwks_json  = each.value.jwks_json
  }
}

resource "google_service_account_iam_member" "velero" {
  for_each = var.clusters

  service_account_id = google_service_account.velero[each.key].name
  role               = "roles/iam.workloadIdentityUser"
  member             = "principal://iam.googleapis.com/${google_iam_workload_identity_pool.velero[each.key].name}/subject/${local.subject}"
}
