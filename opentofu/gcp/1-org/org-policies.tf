# Adopt the 3 pre-existing org policies released from 0-bootstrap without recreation.
import {
  to = google_org_policy_policy.skip_default_network_creation
  id = "organizations/388691868909/policies/compute.skipDefaultNetworkCreation"
}

import {
  to = google_org_policy_custom_constraint.skip_auto_create_subnets
  id = "organizations/388691868909/customConstraints/custom.skipAutoCreateSubnetworks"
}

import {
  to = google_org_policy_policy.skip_auto_create_subnets
  id = "organizations/388691868909/policies/custom.skipAutoCreateSubnetworks"
}

# Adopt Google's Secure-by-Default org policies pre-created on post-May-2024 orgs.
import {
  to = google_org_policy_policy.enforced_booleans["iam.disableServiceAccountKeyCreation"]
  id = "organizations/388691868909/policies/iam.disableServiceAccountKeyCreation"
}

import {
  to = google_org_policy_policy.enforced_booleans["iam.automaticIamGrantsForDefaultServiceAccounts"]
  id = "organizations/388691868909/policies/iam.automaticIamGrantsForDefaultServiceAccounts"
}

import {
  to = google_org_policy_policy.enforced_booleans["storage.uniformBucketLevelAccess"]
  id = "organizations/388691868909/policies/storage.uniformBucketLevelAccess"
}

resource "google_org_policy_policy" "skip_default_network_creation" {
  name   = "${local.org_name}/policies/compute.skipDefaultNetworkCreation"
  parent = local.org_name

  spec {
    rules {
      enforce = "TRUE"
    }
  }
}

resource "google_org_policy_custom_constraint" "skip_auto_create_subnets" {
  name         = "custom.skipAutoCreateSubnetworks"
  parent       = local.org_name
  display_name = "skipAutoCreateSubnetworks"
  description  = "VPC networks must use custom subnet mode (autoCreateSubnetworks=false)"

  action_type    = "ALLOW"
  condition      = "resource.autoCreateSubnetworks == false"
  method_types   = ["CREATE", "UPDATE"]
  resource_types = ["compute.googleapis.com/Network"]
}

resource "google_org_policy_policy" "skip_auto_create_subnets" {
  name   = "${local.org_name}/policies/${google_org_policy_custom_constraint.skip_auto_create_subnets.name}"
  parent = local.org_name

  spec {
    rules {
      enforce = "TRUE"
    }
  }
}

# Google Cloud Security Foundations Baseline Org Policies
locals {
  enforced_boolean_org_policies = toset([
    "iam.disableServiceAccountKeyCreation",
    "iam.automaticIamGrantsForDefaultServiceAccounts",
    "storage.uniformBucketLevelAccess",
    "storage.publicAccessPrevention",
    "compute.requireOsLogin",
    "compute.requireShieldedVm",
  ])
}

resource "google_org_policy_policy" "enforced_booleans" {
  for_each = local.enforced_boolean_org_policies

  name   = "${local.org_name}/policies/${each.value}"
  parent = local.org_name

  spec {
    rules {
      enforce = "TRUE"
    }
  }
}

resource "google_org_policy_policy" "resource_locations" {
  name   = "${local.org_name}/policies/gcp.resourceLocations"
  parent = local.org_name

  spec {
    rules {
      values {
        allowed_values = var.allowed_resource_locations
      }
    }
  }
}
