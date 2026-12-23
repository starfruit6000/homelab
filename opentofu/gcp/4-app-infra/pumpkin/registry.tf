# Cloud Run cannot pull directly from ghcr.io; this remote repository proxies
# ghcr.io/starfruit6000/homelab/pumpkin-manager while GKE Autopilot public nodes
# pull upstream container images directly.
resource "google_artifact_registry_repository" "ghcr" {
  location               = local.default_region
  repository_id          = "ghcr"
  description            = "Remote repository proxying ghcr.io for the pumpkin-manager Cloud Run service."
  format                 = "DOCKER"
  mode                   = "REMOTE_REPOSITORY"
  cleanup_policy_dry_run = false

  remote_repository_config {
    description = "Pull-through remote repository for GitHub Container Registry public images."

    common_repository {
      uri = "https://ghcr.io"
    }
  }

  cleanup_policies {
    id     = "delete-old-cached-versions"
    action = "DELETE"

    condition {
      tag_state  = "ANY"
      older_than = "604800s"
    }
  }

  cleanup_policies {
    id     = "keep-recent-versions"
    action = "KEEP"

    most_recent_versions {
      keep_count = 3
    }
  }
}

# Required because org policy iam.automaticIamGrantsForDefaultServiceAccounts is
# enforced: allows GKE Autopilot nodes to emit logs and Managed Prometheus metrics.
resource "google_project_iam_member" "gke_node_sa" {
  project = local.project.project_id
  role    = "roles/container.defaultNodeServiceAccount"
  member  = "serviceAccount:${local.project.project_number}-compute@developer.gserviceaccount.com"
}
