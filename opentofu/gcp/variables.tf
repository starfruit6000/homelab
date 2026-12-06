variable "project_id" {
  type    = string
  default = "state-fb107052ecea5c81"
}

variable "region" {
  type    = string
  default = "europe-west10"
}

variable "readonly_user" {
  description = "Daily Google Account (strictly read-only max; used for GCP Console browsing and agy MCP)."
  type        = string
  default     = "gorgonzola5000@michalek.sh"
}

variable "admin_user" {
  description = "Privileged Google Account used for org administration, OpenTofu bootstrap, and Cloud Build approvals."
  type        = string
  default     = "xmaciejmichalek@gmail.com"
}

variable "allowed_resource_locations" {
  description = "Allowed GCP resource locations enforced org-wide via constraints/gcp.resourceLocations."
  type        = list(string)
  default     = ["in:eu-locations"]
}

variable "org_monthly_budget_amount" {
  description = "Monthly organization-wide billing budget amount (in the billing account's native currency)."
  type        = number
  default     = 150
}

variable "pumpkin_monthly_budget_amount" {
  description = "Monthly billing budget amount for the gcp-pumpkin production project (in the billing account's native currency)."
  type        = number
  default     = 50
}
