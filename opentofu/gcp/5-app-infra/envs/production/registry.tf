# Artifact Registry remote caching repositories (0.5 GB Always Free).
# Lets private GKE Autopilot nodes pull upstream public images over Private Google Access
# with zero Cloud NAT / outbound internet egress.

resource "google_artifact_registry_repository" "dockerhub" {
  project       = local.project_id
  location      = var.region
  repository_id = "dockerhub"
  format        = "DOCKER"
  mode          = "REMOTE_REPOSITORY"

  remote_repository_config {
    description = "Pull-through cache for Docker Hub public images"

    docker_repository {
      public_repository = "DOCKER_HUB"
    }
  }

  depends_on = [google_project_service.this["artifactregistry.googleapis.com"]]
}

resource "google_artifact_registry_repository" "ghcr" {
  project       = local.project_id
  location      = var.region
  repository_id = "ghcr"
  format        = "DOCKER"
  mode          = "REMOTE_REPOSITORY"

  remote_repository_config {
    description = "Pull-through cache for GitHub Container Registry public images"

    common_repository {
      uri = "https://ghcr.io"
    }
  }

  depends_on = [google_project_service.this["artifactregistry.googleapis.com"]]
}

# Required when org policy iam.automaticIamGrantsForDefaultServiceAccounts is enforced:
# lets GKE Autopilot nodes pull from Artifact Registry and push logs/Managed Prometheus metrics.
resource "google_project_iam_member" "gke_node_sa" {
  for_each = toset([
    "roles/container.defaultNodeServiceAccount",
    "roles/artifactregistry.reader",
  ])

  project = local.project_id
  role    = each.value
  member  = "serviceAccount:${google_storage_bucket.world_imports.project_number}-compute@developer.gserviceaccount.com"
}
