resource "google_service_account" "pumpkin_manager" {
  account_id   = "pumpkin-manager"
  display_name = "Pumpkin Manager API"
  description  = "Runtime service account for the pumpkin-manager Cloud Run service."
}

# Grants only GKE cluster discovery and authentication via ADC; Kubernetes API
# operations are restricted in-cluster by Role/pumpkin-manager and a
# ValidatingAdmissionPolicy scoped to the gcp-pumpkin namespace.
resource "google_project_iam_member" "pumpkin_manager_cluster_viewer" {
  project = local.project.project_id
  role    = "roles/container.clusterViewer"
  member  = "serviceAccount:${google_service_account.pumpkin_manager.email}"
}

resource "google_service_account" "pumpkin_scheduler" {
  account_id   = "pumpkin-scheduler"
  display_name = "Pumpkin Idle Cleanup Scheduler"
  description  = "Dedicated OIDC identity for the Cloud Scheduler idle LoadBalancer cleanup job."
}

resource "google_cloud_run_v2_service" "pumpkin_manager" {
  name                 = "pumpkin-manager"
  location             = local.default_region
  ingress              = "INGRESS_TRAFFIC_ALL"
  invoker_iam_disabled = true
  deletion_protection  = false

  template {
    service_account = google_service_account.pumpkin_manager.email
    timeout         = "60s"

    scaling {
      min_instance_count = 0
      max_instance_count = 2
    }

    containers {
      image = local.manager_image

      ports {
        container_port = 8080
      }

      resources {
        limits = {
          cpu    = "1"
          memory = "256Mi"
        }
        cpu_idle          = true
        startup_cpu_boost = false
      }

      startup_probe {
        http_get {
          path = "/healthz"
        }
      }

      liveness_probe {
        http_get {
          path = "/healthz"
        }
      }

      env {
        name  = "GKE_DNS_ENDPOINT"
        value = "https://${google_container_cluster.gcp_pumpkin.control_plane_endpoints_config[0].dns_endpoint_config[0].endpoint}"
      }

      env {
        name  = "K8S_NAMESPACE"
        value = "gcp-pumpkin"
      }

      env {
        name  = "K8S_STATEFULSET_NAME"
        value = "pumpkin"
      }

      env {
        name  = "K8S_SERVICE_NAME"
        value = "pumpkin-public"
      }

      env {
        name  = "MINECRAFT_PORT"
        value = "25565"
      }

      env {
        name  = "ALLOWED_WEB_ORIGIN"
        value = "https://storage.googleapis.com"
      }

      env {
        name  = "PLAYER_OIDC_ISSUER"
        value = "https://accounts.google.com"
      }

      env {
        name  = "PLAYER_OIDC_AUDIENCE"
        value = var.player_oidc_audience
      }

      env {
        name  = "FIRESTORE_PROJECT_ID"
        value = local.project.project_id
      }

      env {
        name  = "FIRESTORE_DATABASE"
        value = google_firestore_database.default.name
      }

      env {
        name  = "FIRESTORE_PLAYERS_COLLECTION"
        value = "players"
      }

      env {
        name  = "SCHEDULER_OIDC_ISSUER"
        value = "https://accounts.google.com"
      }

      env {
        name  = "SCHEDULER_OIDC_AUDIENCE"
        value = local.scheduler_oidc_audience
      }

      env {
        name  = "SCHEDULER_SA_EMAIL"
        value = google_service_account.pumpkin_scheduler.email
      }

      env {
        name  = "STARTUP_GRACE_PERIOD"
        value = var.startup_grace_period
      }

      env {
        name  = "STARTUP_TIMEOUT"
        value = var.startup_timeout
      }
    }
  }

  depends_on = [
    google_project_iam_member.pumpkin_manager_cluster_viewer,
    google_project_iam_member.pumpkin_manager_datastore_viewer,
  ]
}

resource "google_cloud_scheduler_job" "idle_cleanup" {
  name             = "pumpkin-idle-cleanup"
  description      = "Triggers idle LoadBalancer cleanup on pumpkin-manager."
  region           = local.default_region
  schedule         = var.cleanup_schedule
  time_zone        = "Etc/UTC"
  attempt_deadline = "60s"

  retry_config {
    retry_count          = 3
    min_backoff_duration = "5s"
    max_backoff_duration = "30s"
  }

  http_target {
    http_method = "POST"
    uri         = "${google_cloud_run_v2_service.pumpkin_manager.uri}/internal/cleanup"

    oidc_token {
      service_account_email = google_service_account.pumpkin_scheduler.email
      audience              = local.scheduler_oidc_audience
    }
  }
}
