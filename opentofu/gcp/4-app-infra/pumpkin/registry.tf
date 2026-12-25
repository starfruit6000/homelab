resource "google_artifact_registry_repository" "dockerhub" {
  location      = local.default_region
  repository_id = "dockerhub"
  format        = "DOCKER"
  mode          = "REMOTE_REPOSITORY"

  remote_repository_config {
    description = "Pull-through cache for Docker Hub public images."

    docker_repository {
      public_repository = "DOCKER_HUB"
    }
  }
}

resource "google_artifact_registry_repository" "ghcr" {
  location      = local.default_region
  repository_id = "ghcr"
  format        = "DOCKER"
  mode          = "REMOTE_REPOSITORY"

  remote_repository_config {
    description = "Pull-through cache for GitHub Container Registry public images."

    common_repository {
      uri = "https://ghcr.io"
    }
  }
}

resource "google_artifact_registry_repository" "pumpkin_manager" {
  location      = local.default_region
  repository_id = "pumpkin-manager"
  description   = "Container images for the pumpkin-manager Cloud Run service."
  format        = "DOCKER"
  mode          = "STANDARD_REPOSITORY"
}

# Required because org policy iam.automaticIamGrantsForDefaultServiceAccounts is
# enforced: allows GKE Autopilot nodes to pull from Artifact Registry and emit
# logs and Managed Prometheus metrics.
resource "google_project_iam_member" "gke_node_sa" {
  for_each = toset([
    "roles/container.defaultNodeServiceAccount",
    "roles/artifactregistry.reader",
  ])

  project = local.project.project_id
  role    = each.value
  member  = "serviceAccount:${local.project.project_number}-compute@developer.gserviceaccount.com"
}
