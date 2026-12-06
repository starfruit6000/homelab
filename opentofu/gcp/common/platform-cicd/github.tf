resource "google_cloudbuildv2_connection" "github" {
  project  = var.project_id
  location = var.region
  name     = "homelab-github"

  github_config {
    app_installation_id = var.github_app_installation_id
    authorizer_credential {
      oauth_token_secret_version = var.github_oauth_token_secret_version
    }
  }
}

resource "google_cloudbuildv2_repository" "homelab" {
  project           = var.project_id
  location          = var.region
  name              = "starfruit6000-homelab"
  parent_connection = google_cloudbuildv2_connection.github.name
  remote_uri        = var.github_repo_uri
}
