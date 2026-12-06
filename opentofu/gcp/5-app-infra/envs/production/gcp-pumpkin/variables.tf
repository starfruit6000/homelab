variable "project_id" {
  description = "GCP project ID created by opentofu/gcp/4-projects/envs/production (output project_ids[\"gcp-pumpkin\"])."
  type        = string
}

variable "region" {
  description = "GCP region for GKE Autopilot ARM64 workloads (must match 3-networks-svpc Shared VPC subnet region)."
  type        = string
  default     = "europe-west3"
}

variable "state_bucket" {
  type    = string
  default = "state-fb107052ecea5c81"
}

variable "networks_state_prefix" {
  type    = string
  default = "3-networks-svpc/production"
}

variable "world_source_bucket" {
  description = "Optional existing GCS bucket name containing the Minecraft world to import. Grants Workload Identity read-only access to ns/gcp-pumpkin/sa/world-importer."
  type        = string
  default     = ""
}
