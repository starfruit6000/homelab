# Dedicated platform-iam project in the common/ folder used as the quota/billing
# project for read-only CLI/MCP calls (and future shared platform services).
resource "random_id" "platform_iam_suffix" {
  byte_length = 8
}

resource "google_project" "platform_iam" {
  name            = "platform-iam"
  project_id      = "platform-iam-${random_id.platform_iam_suffix.hex}"
  folder_id       = google_folder.environments["common"].folder_id
  billing_account = data.google_billing_account.this.id
  deletion_policy = "DELETE"
}

resource "google_project_service" "platform_iam" {
  for_each = toset([
    "iam.googleapis.com",
    "cloudresourcemanager.googleapis.com",
    "cloudasset.googleapis.com",
    "serviceusage.googleapis.com",
  ])

  project = google_project.platform_iam.project_id
  service = each.value
}

# =============================================================================
# Dual-Account IAM Bindings (Standalone Org — Scoped by Environment Folder)
# =============================================================================

locals {
  readonly_member = "user:${var.readonly_user}"
  admin_member    = "user:${var.admin_user}"

  # Application environment folders (excludes common/ so state-* .tfstate stays private).
  app_environment_folders = toset(["development", "testing", "production"])

  # --- gorgonzola5000@michalek.sh (Strictly Read-Only Max) ---
  readonly_org_roles = toset([
    "roles/browser",
    "roles/orgpolicy.policyViewer",
  ])

  # Granular control-plane read roles on application environment folders only.
  # Deliberately excludes roles/viewer, storage object reads, secret payloads,
  # and the common/ folder (state-*).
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

  # --- xmaciejmichalek@gmail.com (Privileged Admin) ---
  # Note: roles/orgpolicy.policyAdmin is already managed in main.tf (policy_admin).
  admin_org_roles = toset([
    "roles/resourcemanager.organizationAdmin",
    "roles/resourcemanager.folderAdmin",
    "roles/resourcemanager.projectCreator",
    "roles/resourcemanager.projectMover",
    "roles/iam.securityAdmin",
    "roles/billing.user",
  ])

  admin_common_folder_roles = toset([
    "roles/editor",
    "roles/resourcemanager.projectIamAdmin",
    "roles/storage.admin",
  ])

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

# Read-only account bindings
resource "google_project_iam_member" "readonly_quota_consumer" {
  project = google_project.platform_iam.project_id
  role    = "roles/serviceusage.serviceUsageConsumer"
  member  = local.readonly_member

  depends_on = [google_project_service.platform_iam["serviceusage.googleapis.com"]]
}

resource "google_organization_iam_member" "readonly_org" {
  for_each = local.readonly_org_roles

  org_id = data.google_organization.this.org_id
  role   = each.value
  member = local.readonly_member
}

resource "google_folder_iam_member" "readonly_environments" {
  for_each = local.readonly_env_bindings

  folder = google_folder.environments[each.value.env].name
  role   = each.value.role
  member = local.readonly_member
}

# Privileged admin account bindings
resource "google_organization_iam_member" "admin_org" {
  for_each = local.admin_org_roles

  org_id = data.google_organization.this.org_id
  role   = each.value
  member = local.admin_member
}

resource "google_billing_account_iam_member" "admin_billing" {
  billing_account_id = data.google_billing_account.this.id
  role               = "roles/billing.admin"
  member             = local.admin_member
}

resource "google_folder_iam_member" "admin_common" {
  for_each = local.admin_common_folder_roles

  folder = google_folder.environments["common"].name
  role   = each.value
  member = local.admin_member
}

resource "google_folder_iam_member" "admin_environments" {
  for_each = local.admin_env_bindings

  folder = google_folder.environments[each.value.env].name
  role   = each.value.role
  member = local.admin_member
}

output "platform_iam_project_id" {
  description = "Quota/billing project ID to configure in CLOUDSDK_BILLING_QUOTA_PROJECT for gorgonzola5000."
  value       = google_project.platform_iam.project_id
}

output "readonly_user" {
  description = "Read-only Google Account for daily Console browsing and agy MCP."
  value       = var.readonly_user
}

output "admin_user" {
  description = "Privileged Google Account for OpenTofu bootstrap, org governance, and Cloud Build approvals."
  value       = var.admin_user
}
