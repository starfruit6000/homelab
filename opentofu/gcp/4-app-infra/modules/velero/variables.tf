variable "project_id" {
  type = string
}

variable "location" {
  type = string
}

variable "primary" {
  type = string
}

variable "standby" {
  type = string
}

variable "force_destroy" {
  type    = bool
  default = false
}

variable "clusters" {
  type = map(object({
    issuer_uri = string
    jwks_json  = string
  }))
  default = {}

  validation {
    condition     = alltrue([for k in keys(var.clusters) : contains([var.primary, var.standby], k)])
    error_message = "Cluster keys must match primary or standby."
  }
}
