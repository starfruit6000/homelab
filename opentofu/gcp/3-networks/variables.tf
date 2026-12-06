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

variable "billing_project" {
  type    = string
  default = "state-986ecc0fd7e6ac68"
}

variable "region" {
  description = "Primary European region for the production Shared VPC GKE subnet and Cloud NAT."
  type        = string
  default     = "europe-west3"
}
