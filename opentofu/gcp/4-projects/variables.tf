variable "state_bucket" {
  type    = string
  default = "state-fb107052ecea5c81"
}

variable "bootstrap_state_prefix" {
  type    = string
  default = "state-fb107052ecea5c81"
}

variable "org_state_prefix" {
  type    = string
  default = "1-org"
}

variable "networks_state_prefix" {
  type    = string
  default = "3-networks"
}

variable "billing_project" {
  type    = string
  default = "state-986ecc0fd7e6ac68"
}

variable "region" {
  type    = string
  default = "europe-west10"
}

variable "pumpkin_monthly_budget_amount" {
  description = "Monthly billing budget amount for the gcp-pumpkin production project (in the billing account's native currency)."
  type        = number
  default     = 50
}
