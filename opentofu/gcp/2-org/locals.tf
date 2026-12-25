locals {
  bootstrap        = data.terraform_remote_state.bootstrap.outputs
  group_developers = "gcp-developers@${data.google_organization.org.domain}"

  developer_org_roles = toset([
    "roles/browser",
    "roles/cloudbuild.builds.viewer",
    "roles/cloudbuild.connectionViewer",
    "roles/iam.securityReviewer",
    "roles/logging.viewer",
    "roles/orgpolicy.policyViewer",
    "roles/serviceusage.serviceUsageConsumer",
  ])

  boolean_org_policies = {
    "compute.disableNestedVirtualization"                        = null
    "compute.disableSerialPortAccess"                            = null
    "compute.managed.restrictProtocolForwardingCreationForTypes" = jsonencode({ allowedSchemes = ["INTERNAL"] })
    "compute.requireOsLogin"                                     = null
    "compute.skipDefaultNetworkCreation"                         = null
    "essentialcontacts.managed.allowedContactDomains"            = jsonencode({ allowedDomains = ["@${data.google_organization.org.domain}"] })
    "iam.automaticIamGrantsForDefaultServiceAccounts"            = null
    "iam.disableServiceAccountKeyCreation"                       = null
    "iam.disableServiceAccountKeyUpload"                         = null
    "iam.managed.disableServiceAccountKeyCreation"               = null
    "sql.restrictPublicIp"                                       = null
    "storage.publicAccessPrevention"                             = null
    "storage.uniformBucketLevelAccess"                           = null
  }

  list_org_policies = {
    "iam.allowedPolicyMemberDomains" = {
      allow = [data.google_organization.org.directory_customer_id]
      deny  = []
    }
  }
}
