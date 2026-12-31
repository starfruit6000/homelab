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
  display_name = "Pumpkin DNS Sync Workflow and Eventarc trigger"
}

resource "google_project_iam_member" "dns_sync_roles" {
  for_each = toset([
    "roles/compute.viewer",
    "roles/eventarc.eventReceiver",
    "roles/logging.logWriter",
    "roles/workflows.invoker",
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

resource "google_workflows_workflow" "dns_sync" {
  name                = "pumpkin-dns-sync"
  region              = local.default_region
  service_account     = google_service_account.dns_sync.id
  deletion_protection = false
  call_log_level      = "LOG_ERRORS_ONLY"

  user_env_vars = {
    CLOUDFLARE_ZONE_ID         = "ad97faa5ff7000da7368978b11d6f6b8"
    CLOUDFLARE_RECORD_ID       = "18d68c6ab2106f723e5693d41485f45d"
    CLOUDFLARE_TOKEN_SECRET_ID = google_secret_manager_secret.cloudflare_api_token.secret_id
  }

  source_contents = file("${path.module}/dns_sync.yaml")

  depends_on = [
    google_project_iam_member.dns_sync_roles,
    google_secret_manager_secret_iam_member.dns_sync_cloudflare_token,
  ]
}

resource "google_pubsub_topic" "pumpkin_pod_binding" {
  name = "pumpkin-pod-binding"
}

resource "google_logging_project_sink" "pumpkin_pod_binding" {
  name                   = "pumpkin-pod-binding"
  destination            = "pubsub.googleapis.com/${google_pubsub_topic.pumpkin_pod_binding.id}"
  unique_writer_identity = true
  filter                 = <<-EOT
    logName="projects/${local.project.project_id}/logs/cloudaudit.googleapis.com%2Factivity"
    AND protoPayload.serviceName="k8s.io"
    AND protoPayload.methodName="io.k8s.core.v1.pods.binding.create"
    AND protoPayload.resourceName="core/v1/namespaces/gcp-pumpkin/pods/pumpkin-0/binding"
  EOT
}

resource "google_pubsub_topic_iam_member" "pumpkin_pod_binding_sink_publisher" {
  topic  = google_pubsub_topic.pumpkin_pod_binding.name
  role   = "roles/pubsub.publisher"
  member = google_logging_project_sink.pumpkin_pod_binding.writer_identity
}

resource "google_eventarc_trigger" "pumpkin_dns_sync" {
  name            = "pumpkin-dns-sync"
  location        = local.default_region
  service_account = google_service_account.dns_sync.email

  matching_criteria {
    attribute = "type"
    value     = "google.cloud.pubsub.topic.v1.messagePublished"
  }

  transport {
    pubsub {
      topic = google_pubsub_topic.pumpkin_pod_binding.id
    }
  }

  destination {
    workflow = google_workflows_workflow.dns_sync.id
  }

  depends_on = [google_project_iam_member.dns_sync_roles]
}
