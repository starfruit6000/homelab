locals {
  readonly_org_roles = toset([
    "roles/browser",
    "roles/orgpolicy.policyViewer",
  ])

  # Granular control-plane read roles on application environment folders only.
  # Deliberately excludes roles/viewer, storage object reads, secret payloads,
  # and common/ (state-*).
  readonly_env_roles = toset([
    "roles/cloudasset.viewer",
    "roles/compute.viewer",
    "roles/container.viewer",
    "roles/monitoring.viewer",
    "roles/logging.viewer",
    "roles/iam.securityReviewer",
    "roles/serviceusage.serviceUsageConsumer",
    "roles/mcp.toolUser",
  ])

  readonly_env_bindings = {
    for pair in setproduct(local.app_environment_folders, local.readonly_env_roles) :
    "${pair[0]}/${pair[1]}" => {
      env  = pair[0]
      role = pair[1]
    }
  }

  admin_env_roles = toset([
    "roles/editor",
    "roles/resourcemanager.projectIamAdmin",
    "roles/secretmanager.admin",
    "roles/gkebackup.admin",
  ])

  admin_env_bindings = {
    for pair in setproduct(local.app_environment_folders, local.admin_env_roles) :
    "${pair[0]}/${pair[1]}" => {
      env  = pair[0]
      role = pair[1]
    }
  }
}

# --- Read-only daily account (gorgonzola5000x@gmail.com) ---
resource "google_organization_iam_member" "readonly_org" {
  for_each = local.readonly_org_roles

  org_id = local.org_id
  role   = each.value
  member = local.readonly_member
}

resource "google_folder_iam_member" "readonly_environments" {
  for_each = local.readonly_env_bindings

  folder = google_folder.environments[each.value.env].name
  role   = each.value.role
  member = local.readonly_member
}

# --- Privileged admin account (xmaciejmichalek@gmail.com) ---
resource "google_folder_iam_member" "admin_environments" {
  for_each = local.admin_env_bindings

  folder = google_folder.environments[each.value.env].name
  role   = each.value.role
  member = local.admin_member
}

# --- Cloud Build deployer SAs scoped to environment folders ---
resource "google_folder_iam_member" "tofu_plan_production" {
  for_each = toset([
    "roles/compute.viewer",
    "roles/container.viewer",
    "roles/gkebackup.viewer",
    "roles/iam.securityReviewer",
    "roles/secretmanager.viewer",
    "roles/serviceusage.serviceUsageConsumer",
    "roles/serviceusage.serviceUsageViewer",
  ])

  folder = google_folder.environments["production"].name
  role   = each.value
  member = "serviceAccount:${local.cicd_sas.tofu_plan}"
}

resource "google_folder_iam_member" "tofu_apply_prod" {
  for_each = local.admin_env_roles

  folder = google_folder.environments["production"].name
  role   = each.value
  member = "serviceAccount:${local.cicd_sas.tofu_apply_prod}"
}

resource "google_folder_iam_member" "tofu_apply_org_environments" {
  for_each = {
    for pair in setproduct(local.app_environment_folders, toset([
      "roles/resourcemanager.folderIamAdmin",
      "roles/resourcemanager.projectIamAdmin",
      "roles/compute.networkAdmin",
      "roles/serviceusage.serviceUsageAdmin",
    ])) :
    "${pair[0]}/${pair[1]}" => {
      env  = pair[0]
      role = pair[1]
    }
  }

  folder = google_folder.environments[each.value.env].name
  role   = each.value.role
  member = "serviceAccount:${local.cicd_sas.tofu_apply_org}"
}
