# Resource hierarchy based on application environments:
# https://docs.cloud.google.com/architecture/landing-zones/decide-resource-hierarchy
locals {
  environment_folders = {
    common      = "common"
    development = "development"
    testing     = "testing"
    production  = "production"
  }
}

resource "google_folder" "environments" {
  for_each = local.environment_folders

  display_name = each.value
  parent       = data.google_organization.this.name
}

output "environment_folders" {
  description = "Top-level application environment folders under the organization."
  value = {
    for env, folder in google_folder.environments : env => folder.name
  }
}
