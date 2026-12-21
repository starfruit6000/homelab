variable "org_id" {
  description = "GCP Organization ID."
  type        = string
}

variable "billing_account" {
  description = "GCP Billing Account ID linked to created projects."
  type        = string
}

variable "group_org_admins" {
  description = "Pre-existing Google Group email for GCP Organization Administrators."
  type        = string
}

variable "group_billing_admins" {
  description = "Pre-existing Google Group email for GCP Billing Administrators."
  type        = string
}

variable "default_region" {
  description = "Default GCP region for bootstrap resources."
  type        = string
  default     = "europe-west10"
}
