locals {
  import_boolean_org_policies = toset([
    "compute.managed.restrictProtocolForwardingCreationForTypes",
    "essentialcontacts.managed.allowedContactDomains",
    "iam.automaticIamGrantsForDefaultServiceAccounts",
    "iam.disableServiceAccountKeyUpload",
    "iam.managed.disableServiceAccountKeyCreation",
    "storage.uniformBucketLevelAccess",
  ])
}

import {
  for_each = local.import_boolean_org_policies
  to       = module.org_policy_boolean[each.key].google_org_policy_policy.org_policy_boolean[0]
  id       = "organizations/${local.bootstrap.org_id}/policies/${each.key}"
}

import {
  to = module.org_policy_list["iam.allowedPolicyMemberDomains"].google_org_policy_policy.organization_policy[0]
  id = "organizations/${local.bootstrap.org_id}/policies/iam.allowedPolicyMemberDomains"
}
