resource "google_storage_bucket" "function_source" {
  name                        = "gcf-v2-sources-${local.project.project_number}-${local.default_region}"
  location                    = local.default_region
  storage_class               = "STANDARD"
  public_access_prevention    = "enforced"
  uniform_bucket_level_access = true
  force_destroy               = true
}

resource "google_storage_bucket_iam_member" "gcf_sources_agent" {
  bucket = google_storage_bucket.function_source.name
  role   = "roles/storage.objectAdmin"
  member = "serviceAccount:service-${local.project.project_number}@gcf-admin-robot.iam.gserviceaccount.com"

  lifecycle {
    replace_triggered_by = [google_storage_bucket.function_source]
  }
}

data "archive_file" "dns_sync" {
  type        = "zip"
  source_dir  = "${path.module}/functions/dns-sync"
  output_path = "${path.module}/.tmp/dns-sync.zip"
  excludes    = ["*_test.go"]
}

resource "google_storage_bucket_object" "dns_sync_source" {
  bucket = google_storage_bucket.function_source.name
  name   = "dns-sync-${data.archive_file.dns_sync.output_md5}.zip"
  source = data.archive_file.dns_sync.output_path
}

resource "google_secret_manager_secret" "cloudflare_api_token" {
  secret_id = "cloudflare-api-token"

  replication {
    user_managed {
      replicas {
        location = local.default_region
      }
    }
  }
}

resource "google_service_account" "dns_sync" {
  account_id   = "pumpkin-dns-sync"
  display_name = "Pumpkin DNS Sync Cloud Run function"
}

resource "google_project_iam_member" "dns_sync_roles" {
  for_each = toset([
    "roles/compute.viewer",
    "roles/eventarc.eventReceiver",
  ])

  project = local.project.project_id
  role    = each.value
  member  = "serviceAccount:${google_service_account.dns_sync.email}"
}

resource "google_secret_manager_secret_iam_member" "dns_sync_cloudflare_token" {
  secret_id = google_secret_manager_secret.cloudflare_api_token.id
  role      = "roles/secretmanager.secretAccessor"
  member    = "serviceAccount:${google_service_account.dns_sync.email}"
}

resource "google_cloudfunctions2_function" "dns_sync" {
  name     = "pumpkin-dns-sync"
  location = local.default_region

  build_config {
    runtime         = "go${replace(regex("(?m)^go\\s+(\\d+\\.\\d+)", file("${path.module}/functions/dns-sync/go.mod"))[0], ".", "")}"
    entry_point     = "SyncDNS"
    service_account = "projects/${local.project.project_id}/serviceAccounts/${local.project.service_account_email}"

    source {
      storage_source {
        bucket = google_storage_bucket.function_source.name
        object = google_storage_bucket_object.dns_sync_source.name
      }
    }
  }

  service_config {
    ingress_settings      = "ALLOW_INTERNAL_ONLY"
    min_instance_count    = 0
    max_instance_count    = 1
    available_memory      = "256M"
    timeout_seconds       = 60
    service_account_email = google_service_account.dns_sync.email

    environment_variables = {
      GCP_PROJECT_ID          = local.project.project_id
      CLOUDFLARE_ZONE_ID      = "ad97faa5ff7000da7368978b11d6f6b8"
      CLOUDFLARE_RECORD_ID    = "18d68c6ab2106f723e5693d41485f45d"
      CLOUDFLARE_TOKEN_SECRET = "${google_secret_manager_secret.cloudflare_api_token.id}/versions/latest"
    }
  }

  event_trigger {
    trigger_region        = local.default_region
    event_type            = "google.cloud.audit.log.v1.written"
    retry_policy          = "RETRY_POLICY_RETRY"
    service_account_email = google_service_account.dns_sync.email

    event_filters {
      attribute = "serviceName"
      value     = "k8s.io"
    }

    event_filters {
      attribute = "methodName"
      value     = "io.k8s.core.v1.pods.binding.create"
    }

    event_filters {
      attribute = "resourceName"
      value     = "core/v1/namespaces/gcp-pumpkin/pods/pumpkin-0/binding"
    }
  }

  depends_on = [
    google_project_iam_member.dns_sync_roles,
    google_secret_manager_secret_iam_member.dns_sync_cloudflare_token,
    google_storage_bucket_iam_member.gcf_sources_agent,
  ]
}

resource "google_cloud_run_v2_service_iam_member" "dns_sync_invoker" {
  location = local.default_region
  name     = google_cloudfunctions2_function.dns_sync.name
  role     = "roles/run.invoker"
  member   = "serviceAccount:${google_service_account.dns_sync.email}"
}
