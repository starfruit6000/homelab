variable "project_id" {
  type    = string
  default = "state-fb107052ecea5c81"
}

variable "region" {
  type    = string
  default = "europe-west10"
}

variable "cicd_region" {
  description = "GCP region for Cloud Build v2 connections, triggers, and tfplans bucket."
  type        = string
  default     = "europe-west3"
}

variable "readonly_user" {
  description = "Daily Google Account (strictly read-only max; used for GCP Console browsing and agy MCP)."
  type        = string
  default     = "gorgonzola5000x@gmail.com"
}

variable "admin_user" {
  description = "Privileged Google Account used for org administration, OpenTofu bootstrap, and Cloud Build approvals."
  type        = string
  default     = "xmaciejmichalek@gmail.com"
}

variable "enable_cloudbuild_triggers" {
  description = "Set true after authorizing the Cloud Build GitHub App in platform-cicd to create GitHub v2 repo & triggers."
  type        = bool
  default     = false
}

variable "github_app_installation_id" {
  description = "GitHub App installation ID for Cloud Build v2 (required when enable_cloudbuild_triggers = true)."
  type        = number
  default     = 0
}

variable "github_oauth_token_secret_version" {
  description = "Secret Manager secret version resource name holding the GitHub OAuth token (required when enable_cloudbuild_triggers = true)."
  type        = string
  default     = ""
}

variable "github_repo_uri" {
  type    = string
  default = "https://github.com/starfruit6000/homelab.git"
}

variable "pumpkin_project_id" {
  description = "gcp-pumpkin project ID from 4-projects/envs/production (optional; enables the prod app-infra trigger)."
  type        = string
  default     = ""
}

variable "pumpkin_world_source_bucket" {
  description = "Optional GCS world bucket passed as -var=world_source_bucket=... to gcp-pumpkin plans/applies."
  type        = string
  default     = ""
}
