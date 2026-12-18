variable "state_bucket" {
  type    = string
  default = "state-fb107052ecea5c81"
}

variable "bootstrap_state_prefix" {
  type    = string
  default = "state-fb107052ecea5c81"
}

variable "billing_project" {
  description = "Quota/billing project for org-level API calls (must have orgpolicy and billingbudgets APIs enabled)."
  type        = string
  default     = "state-986ecc0fd7e6ac68"
}

variable "region" {
  type    = string
  default = "europe-west10"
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
