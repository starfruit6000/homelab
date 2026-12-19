output "bucket" {
  value = google_storage_bucket.velero.name
}

locals {
  providers_by_cluster = {
    for cluster, provider in google_iam_workload_identity_pool_provider.rke2 :
    cluster => "//iam.googleapis.com/${provider.name}"
  }
}

output "identities" {
  description = "Bucket identities for both clusters. Only enrolled clusters have a token audience and credential configuration."
  value = {
    for cluster, account in google_service_account.velero : cluster => {
      service_account = account.email
      pool            = google_iam_workload_identity_pool.velero[cluster].name
      access_mode     = cluster == var.primary ? "ReadWrite" : "ReadOnly"
      subject         = local.subject
      wif_enabled     = contains(keys(var.clusters), cluster)
      token_audience  = contains(keys(var.clusters), cluster) ? "https:${local.providers_by_cluster[cluster]}" : null
      credential_config = contains(keys(var.clusters), cluster) ? {
        type                              = "external_account"
        audience                          = local.providers_by_cluster[cluster]
        subject_token_type                = "urn:ietf:params:oauth:token-type:jwt"
        token_url                         = "https://sts.googleapis.com/v1/token"
        service_account_impersonation_url = "https://iamcredentials.googleapis.com/v1/projects/-/serviceAccounts/${account.email}:generateAccessToken"
        credential_source                 = { file = "/var/run/service-account/token" }
      } : null
    }
  }
}
