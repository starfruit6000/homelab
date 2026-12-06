# Application environment folders (common/ lives in 0-bootstrap):
# https://docs.cloud.google.com/architecture/landing-zones/decide-resource-hierarchy
locals {
  app_environment_folders = toset(["development", "testing", "production"])
}

resource "google_folder" "environments" {
  for_each = local.app_environment_folders

  display_name = each.value
  parent       = local.org_name
}
