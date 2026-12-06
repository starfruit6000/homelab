variable "project_id" {
  description = "platform-cicd project ID from opentofu/gcp/0-bootstrap (output platform_cicd_project_id)."
  type        = string
}

variable "region" {
  description = "GCP region for Cloud Build v2 connections, triggers, and plan artifacts bucket."
  type        = string
  default     = "europe-west3"
}

variable "github_app_installation_id" {
  description = "GitHub App installation ID for the Cloud Build v2 GitHub connection."
  type        = number
}

variable "github_oauth_token_secret_version" {
  description = "Secret Manager secret version resource name holding the GitHub OAuth token created by the Cloud Build GitHub App connection."
  type        = string
}

variable "github_repo_uri" {
  description = "GitHub repository HTTPS URI."
  type        = string
  default     = "https://github.com/starfruit6000/homelab.git"
}

variable "pumpkin_project_id" {
  description = "gcp-pumpkin project ID from opentofu/gcp/3-projects/project-factory (output project_ids[\"gcp-pumpkin\"])."
  type        = string
}

variable "pumpkin_world_source_bucket" {
  description = "Optional GCS world bucket passed as -var=world_source_bucket=... to gcp-pumpkin plans/applies."
  type        = string
  default     = ""
}

variable "admin_user" {
  description = "Privileged admin email granted read access to saved tfplan artifacts."
  type        = string
  default     = "xmaciejmichalek@gmail.com"
}
