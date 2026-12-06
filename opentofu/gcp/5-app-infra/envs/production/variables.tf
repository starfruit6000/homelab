variable "region" {
  description = "GCP region for production GKE Autopilot workloads (must match 3-networks-svpc Shared VPC subnet region)."
  type        = string
  default     = "europe-west3"
}

variable "state_bucket" {
  type    = string
  default = "state-fb107052ecea5c81"
}
