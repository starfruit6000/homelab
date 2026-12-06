variable "project_id" {
  description = "GCP project ID created by opentofu/gcp/3-projects/project-factory (output project_ids[\"gcp-pumpkin\"])."
  type        = string
}

variable "region" {
  description = "GCP region for GKE Autopilot ARM64 workloads (europe-west3 supports Autopilot ARM64 natively)."
  type        = string
  default     = "europe-west3"
}

variable "world_source_bucket" {
  description = "Optional existing GCS bucket name containing the Minecraft world to import. Grants Workload Identity read-only access to ns/gcp-pumpkin/sa/world-importer."
  type        = string
  default     = ""
}
