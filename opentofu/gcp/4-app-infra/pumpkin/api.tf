resource "google_service_account" "pumpkin_api" {
  account_id   = "pumpkin-api"
  display_name = "Pumpkin Status and Management Cloud Run API"
}

resource "google_project_iam_member" "pumpkin_api_roles" {
  for_each = toset([
    "roles/container.clusterViewer",
    "roles/logging.logWriter",
  ])

  project = local.project.project_id
  role    = each.value
  member  = "serviceAccount:${google_service_account.pumpkin_api.email}"
}

resource "google_cloud_run_v2_service" "pumpkin_api" {
  name                = "pumpkin-api"
  location            = "europe-west4"
  deletion_protection = false

  template {
    service_account = google_service_account.pumpkin_api.email

    scaling {
      min_instance_count = 0
      max_instance_count = 2
    }

    containers {
      # renovate: datasource=docker depName=ghcr.io/starfruit6000/autumn-api
      image = "ghcr.io/starfruit6000/autumn-api:v0.1.0"

      env {
        name  = "CLUSTER_DNS_ENDPOINT"
        value = google_container_cluster.gcp_pumpkin.control_plane_endpoints_config[0].dns_endpoint_config[0].endpoint
      }

      resources {
        limits = {
          cpu    = "1"
          memory = "512Mi"
        }
        cpu_idle = true
      }
    }
  }

  depends_on = [
    google_project_iam_member.pumpkin_api_roles,
  ]
}

resource "google_cloud_run_v2_service_iam_member" "pumpkin_api_public" {
  location = google_cloud_run_v2_service.pumpkin_api.location
  name     = google_cloud_run_v2_service.pumpkin_api.name
  role     = "roles/run.invoker"
  member   = "allUsers"
}

resource "google_cloud_run_domain_mapping" "pumpkin_status" {
  location = google_cloud_run_v2_service.pumpkin_api.location
  name     = "status.mc.gcp.michalek.sh"

  metadata {
    namespace = local.project.project_id
  }

  spec {
    route_name = google_cloud_run_v2_service.pumpkin_api.name
  }
}
