variable "project_id" {
  type = string
}

variable "primary" {
  type = string
}

variable "standby" {
  type = string
}

variable "clusters" {
  description = "Reviewed RKE2 issuers and public signing keys, keyed by cluster name."
  default     = {}
  nullable    = false
  type = map(object({
    issuer_uri = string
    jwks_json  = string
  }))

  validation {
    condition     = alltrue([for name in keys(var.clusters) : contains([var.primary, var.standby], name)])
    error_message = "Only the primary and standby of this environment can be trusted."
  }

  validation {
    condition = alltrue([for cluster in values(var.clusters) : try(
      startswith(cluster.issuer_uri, "https://") &&
      length(jsondecode(cluster.jwks_json).keys) > 0 &&
      alltrue([for key in jsondecode(cluster.jwks_json).keys :
        !can(key.d) && !can(key.k) && (
          key.kty == "RSA" ? length(key.n) > 0 && length(key.e) > 0 :
          key.kty == "EC" && length(key.x) > 0 && length(key.y) > 0 && length(key.crv) > 0
        )
      ]), false
    )])
    error_message = "Each cluster needs an HTTPS issuer and a nonempty public JWKS from /openid/v1/jwks."
  }

  # Compare public key material, since key IDs can change independently.
  validation {
    condition = length(var.clusters) < 2 ? true : try(length(setintersection([
      for cluster in values(var.clusters) : toset([
        for key in jsondecode(cluster.jwks_json).keys : key.kty == "RSA" ? key.n : "${key.x}:${key.y}"
      ])
    ]...)) == 0, false)
    error_message = "Primary and standby must use separate service account signing keys."
  }
}
