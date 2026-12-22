locals {
  bootstrap = data.terraform_remote_state.bootstrap.outputs

  boolean_org_policies = toset([
    "compute.disableNestedVirtualization",
    "compute.disableSerialPortAccess",
    "compute.requireOsLogin",
    "compute.skipDefaultNetworkCreation",
    "iam.disableServiceAccountKeyCreation",
    "iam.disableServiceAccountKeyUpload",
    "sql.restrictPublicIp",
    "storage.publicAccessPrevention",
    "storage.uniformBucketLevelAccess",
  ])

  list_org_policies = {
    "gcp.resourceLocations" = {
      allow = ["in:eu-locations"]
      deny  = []
    }
  }
}
