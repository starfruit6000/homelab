# Additional Google Cloud Security Foundations Baseline Org Policies
# (Core network & SA key policies remain in main.tf to preserve existing state addresses.)

locals {
  enforced_boolean_org_policies = toset([
    # Prevent default Compute/App Engine SAs from automatically receiving roles/editor.
    "iam.automaticIamGrantsForDefaultServiceAccounts",
    # Enforce Uniform Bucket-Level Access across all GCS buckets org-wide.
    "storage.uniformBucketLevelAccess",
    # Block public GCS buckets org-wide.
    "storage.publicAccessPrevention",
    # Disable project/instance metadata SSH keys in favor of IAM-controlled OS Login.
    "compute.requireOsLogin",
    # Require Shielded VMs (Secure Boot, vTPM, Integrity Monitoring) for all Compute VMs/GKE nodes.
    "compute.requireShieldedVm",
  ])
}

resource "google_org_policy_policy" "enforced_booleans" {
  for_each = local.enforced_boolean_org_policies

  name   = "${data.google_organization.this.name}/policies/${each.value}"
  parent = data.google_organization.this.name

  spec {
    rules {
      enforce = "TRUE"
    }
  }
}

# Restrict all physical resource creation to allowed regions (default: EU-only).
resource "google_org_policy_policy" "resource_locations" {
  name   = "${data.google_organization.this.name}/policies/gcp.resourceLocations"
  parent = data.google_organization.this.name

  spec {
    rules {
      values {
        allowed_values = var.allowed_resource_locations
      }
    }
  }
}
