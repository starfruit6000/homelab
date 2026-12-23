variable "manager_image" {
  type        = string
  default     = ""
  description = "Optional full container image URI override for pumpkin-manager. When empty, defaults to ghcr.io/starfruit6000/homelab/pumpkin-manager pulled via the project Artifact Registry ghcr remote repository with manager_image_tag."
}

variable "manager_image_tag" {
  type        = string
  default     = "latest"
  description = "Tag or digest suffix used when manager_image is empty."
}

variable "player_oidc_audience" {
  type        = string
  default     = ""
  description = "Google OAuth 2.0 Web Client ID for player sign-in."
}

variable "startup_grace_period" {
  type        = string
  default     = "6m"
  description = "Grace period after a start request before idle cleanup may tear down the LoadBalancer Service."
}

variable "startup_timeout" {
  type        = string
  default     = "8m"
  description = "Maximum duration to wait for PumpkinMC to become ready after startup."
}

variable "cleanup_schedule" {
  type        = string
  default     = "*/5 * * * *"
  description = "Cloud Scheduler cron schedule for idle LoadBalancer cleanup."
}
