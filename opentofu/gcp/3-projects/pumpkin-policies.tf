# Project-scoped Organization Policy overrides and compensating guardrails for
# the pumpkin project. Org-wide defaults in 2-org remain unchanged for all other
# projects.

# Allow external protocol forwarding in pumpkin so GKE can provision the
# temporary external TCP LoadBalancer Service for the Minecraft server (#150).
resource "google_org_policy_policy" "pumpkin_protocol_forwarding" {
  name   = "projects/${module.projects["pumpkin"].project_id}/policies/compute.managed.restrictProtocolForwardingCreationForTypes"
  parent = "projects/${module.projects["pumpkin"].project_id}"

  spec {
    rules {
      enforce = "TRUE"
      parameters = jsonencode({
        allowedSchemes = ["INTERNAL", "EXTERNAL"]
      })
    }
  }
}

# Compensating custom constraint: every Cloud Storage bucket in pumpkin other
# than the dedicated static web bucket must explicitly enforce Public Access
# Prevention. In storage.googleapis.com/Bucket custom constraints, resource.name
# is the bare bucket name (not projects/_/buckets/<name>).
resource "google_org_policy_custom_constraint" "pumpkin_enforce_non_web_pap" {
  name           = "custom.pumpkinEnforceNonWebPap"
  parent         = "organizations/${local.bootstrap.org_id}"
  display_name   = "Enforce PAP on non-web Pumpkin buckets"
  description    = "Require publicAccessPrevention=enforced on every Cloud Storage bucket in the pumpkin project except the dedicated static web bucket."
  resource_types = ["storage.googleapis.com/Bucket"]
  method_types   = ["CREATE", "UPDATE"]
  action_type    = "ALLOW"
  condition      = "resource.name == '${module.projects["pumpkin"].project_id}-web' || resource.iamConfiguration.publicAccessPrevention == 'enforced'"
}

resource "google_org_policy_policy" "pumpkin_enforce_non_web_pap" {
  name   = "projects/${module.projects["pumpkin"].project_id}/policies/${google_org_policy_custom_constraint.pumpkin_enforce_non_web_pap.name}"
  parent = "projects/${module.projects["pumpkin"].project_id}"

  spec {
    rules {
      enforce = "TRUE"
    }
  }
}

# Relax the built-in storage.publicAccessPrevention constraint on pumpkin only
# after custom.pumpkinEnforceNonWebPap is enforced and the tfplans bucket is
# created with PAP enforced, so non-web buckets remain continuously protected
# while ${project_id}-web can serve public static assets (#153).
resource "google_org_policy_policy" "pumpkin_public_access_prevention" {
  name   = "projects/${module.projects["pumpkin"].project_id}/policies/storage.publicAccessPrevention"
  parent = "projects/${module.projects["pumpkin"].project_id}"

  spec {
    rules {
      enforce = "FALSE"
    }
  }

  depends_on = [
    google_org_policy_policy.pumpkin_enforce_non_web_pap,
    module.tfplans_bucket,
  ]
}

# Override iam.allowedPolicyMemberDomains on pumpkin so 4-app-infra/pumpkin can
# grant roles/storage.objectViewer to allUsers on ${project_id}-web. Every
# non-web bucket in pumpkin is still blocked from granting allUsers because
# custom.pumpkinEnforceNonWebPap requires bucket-level PAP=enforced, and GCS
# rejects allUsers IAM bindings with HTTP 412 whenever Public Access Prevention
# is enforced.
resource "google_org_policy_policy" "pumpkin_allowed_policy_member_domains" {
  name   = "projects/${module.projects["pumpkin"].project_id}/policies/iam.allowedPolicyMemberDomains"
  parent = "projects/${module.projects["pumpkin"].project_id}"

  spec {
    inherit_from_parent = false

    rules {
      allow_all = "TRUE"
    }
  }

  depends_on = [
    google_org_policy_policy.pumpkin_enforce_non_web_pap,
  ]
}
