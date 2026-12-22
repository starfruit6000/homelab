module "github" {
  source  = "terraform-google-modules/bootstrap/google//modules/cloudbuild_repo_connection"
  version = "~> 13.1"

  project_id                 = local.bootstrap.seed_project_id
  location                   = local.bootstrap.default_region
  cloudbuild_connection_name = "github"

  connection_config = {
    connection_type         = "GITHUBv2"
    github_secret_id        = "projects/${local.bootstrap.seed_project_id}/secrets/cloudbuild-github-token"
    github_app_id_secret_id = "projects/${local.bootstrap.seed_project_id}/secrets/cloudbuild-github-installation-id"
  }

  cloud_build_repositories = {
    homelab = {
      repository_name = "homelab"
      repository_url  = "https://github.com/starfruit6000/homelab.git"
    }
  }
}
