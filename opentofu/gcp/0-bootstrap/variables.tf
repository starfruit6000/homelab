variable "project_id" {
  type    = string
  default = "state-fb107052ecea5c81"
}

variable "region" {
  type    = string
  default = "europe-west10"
}

variable "cicd_region" {
  description = "GCP region for the tfplans GCS bucket."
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
