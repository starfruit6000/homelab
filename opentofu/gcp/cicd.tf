# Dedicated platform-cicd project in common/ hosting Cloud Build v2 triggers,
# immutable plan artifacts, and per-environment keyless deployer Service Accounts.
resource "random_id" "platform_cicd_suffix" {
  byte_length = 8
}

resource "google_project" "platform_cicd" {
  name            = "platform-cicd"
  project_id      = "platform-cicd-${random_id.platform_cicd_suffix.hex}"
  folder_id       = google_folder.environments["common"].folder_id
  billing_account = data.google_billing_account.this.id
  deletion_policy = "DELETE"
}

resource "google_project_service" "platform_cicd" {
  for_each = toset([
    "cloudbuild.googleapis.com",
    "cloudresourcemanager.googleapis.com",
    "iam.googleapis.com",
    "logging.googleapis.com",
    "pubsub.googleapis.com",
    "secretmanager.googleapis.com",
    "serviceusage.googleapis.com",
    "storage.googleapis.com",
  ])

  project = google_project.platform_cicd.project_id
  service = each.value
}

# =============================================================================
# Per-Environment Keyless Service Accounts (Plan vs. Apply Separation)
# =============================================================================

resource "google_service_account" "tofu_plan" {
  project      = google_project.platform_cicd.project_id
  account_id   = "tofu-plan"
  display_name = "OpenTofu Plan (Read-Only)"
  description  = "Read-only SA for Cloud Build PR and main plan triggers. Cannot mutate infra or approve applies."

  depends_on = [google_project_service.platform_cicd["iam.googleapis.com"]]
}

resource "google_service_account" "tofu_apply_prod" {
  project      = google_project.platform_cicd.project_id
  account_id   = "tofu-apply-prod"
  display_name = "OpenTofu Apply (Production)"
  description  = "Approval-gated deployer SA scoped exclusively to the production/ folder and gcp-pumpkin state prefix."

  depends_on = [google_project_service.platform_cicd["iam.googleapis.com"]]
}

resource "google_service_account" "tofu_apply_org" {
  project      = google_project.platform_cicd.project_id
  account_id   = "tofu-apply-org"
  display_name = "OpenTofu Apply (Org & Common)"
  description  = "Approval-gated deployer SA for opentofu/gcp (org policies, folders, projects, common/)."

  depends_on = [google_project_service.platform_cicd["iam.googleapis.com"]]
}

# Cloud Logging writer is required for all user-specified Cloud Build Service Accounts.
resource "google_project_iam_member" "cicd_sa_logs" {
  for_each = {
    plan       = google_service_account.tofu_plan.email
    apply_prod = google_service_account.tofu_apply_prod.email
    apply_org  = google_service_account.tofu_apply_org.email
  }

  project = google_project.platform_cicd.project_id
  role    = "roles/logging.logWriter"
  member  = "serviceAccount:${each.value}"
}

# =============================================================================
# Cloud Build Approval & Visibility Governance (Group-Based)
# =============================================================================

# Only the privileged admin account can approve PENDING builds.
resource "google_project_iam_member" "cicd_admins" {
  for_each = toset([
    "roles/cloudbuild.approver",
    "roles/cloudbuild.builds.editor",
    "roles/viewer",
  ])

  project = google_project.platform_cicd.project_id
  role    = each.value
  member  = local.admin_member
}

# gorgonzola5000 (agy MCP) can inspect build logs, NEVER trigger or approve.
resource "google_project_iam_member" "cicd_readonly_builds_viewer" {
  project = google_project.platform_cicd.project_id
  role    = "roles/cloudbuild.builds.viewer"
  member  = local.readonly_member
}

# Allow tofu-plan to invoke approval-gated apply triggers (does NOT grant cloudbuild.builds.approve).
resource "google_project_iam_member" "tofu_plan_trigger_runner" {
  project = google_project.platform_cicd.project_id
  role    = "roles/cloudbuild.builds.editor"
  member  = "serviceAccount:${google_service_account.tofu_plan.email}"
}

# =============================================================================
# Read-Only Permissions for tofu-plan (Cannot Mutate Infra or State)
# =============================================================================

resource "google_organization_iam_member" "tofu_plan_org" {
  for_each = toset([
    "roles/browser",
    "roles/orgpolicy.policyViewer",
    "roles/iam.securityReviewer",
  ])

  org_id = data.google_organization.this.org_id
  role   = each.value
  member = "serviceAccount:${google_service_account.tofu_plan.email}"
}

resource "google_billing_account_iam_member" "tofu_plan_billing_viewer" {
  billing_account_id = data.google_billing_account.this.id
  role               = "roles/billing.viewer"
  member             = "serviceAccount:${google_service_account.tofu_plan.email}"
}

resource "google_folder_iam_member" "tofu_plan_production" {
  for_each = toset([
    "roles/compute.viewer",
    "roles/container.viewer",
    "roles/gkebackup.viewer",
    "roles/iam.securityReviewer",
    "roles/secretmanager.viewer",
    "roles/serviceusage.serviceUsageConsumer",
    "roles/serviceusage.serviceUsageViewer",
    "roles/storage.legacyBucketReader",
  ])

  folder = google_folder.environments["production"].name
  role   = each.value
  member = "serviceAccount:${google_service_account.tofu_plan.email}"
}

resource "google_folder_iam_member" "tofu_plan_common" {
  for_each = toset([
    "roles/browser",
    "roles/iam.securityReviewer",
    "roles/serviceusage.serviceUsageConsumer",
    "roles/serviceusage.serviceUsageViewer",
    "roles/storage.legacyBucketReader",
  ])

  folder = google_folder.environments["common"].name
  role   = each.value
  member = "serviceAccount:${google_service_account.tofu_plan.email}"
}

# Lock-free plan reads remote state without write access.
resource "google_storage_bucket_iam_member" "tofu_plan_state_reader" {
  bucket = google_storage_bucket.this.name
  role   = "roles/storage.objectViewer"
  member = "serviceAccount:${google_service_account.tofu_plan.email}"
}

# =============================================================================
# Write Permissions for tofu-apply-prod (Scoped Strictly to production/)
# =============================================================================

resource "google_folder_iam_member" "tofu_apply_prod" {
  for_each = local.admin_env_roles

  folder = google_folder.environments["production"].name
  role   = each.value
  member = "serviceAccount:${google_service_account.tofu_apply_prod.email}"
}

# Prefix-conditioned state access: tofu-apply-prod can ONLY touch gcp-pumpkin* state objects.
resource "google_storage_bucket_iam_member" "tofu_apply_prod_state" {
  bucket = google_storage_bucket.this.name
  role   = "roles/storage.objectAdmin"
  member = "serviceAccount:${google_service_account.tofu_apply_prod.email}"

  condition {
    title       = "gcp-pumpkin-state-prefix-only"
    description = "Restrict production deployer SA to gcp-pumpkin state prefix only."
    expression  = "resource.name.startsWith(\"projects/_/buckets/${google_storage_bucket.this.name}/objects/gcp-pumpkin-\")"
  }
}

# =============================================================================
# Write Permissions for tofu-apply-org (Org Governance + common/)
# =============================================================================

resource "google_organization_iam_member" "tofu_apply_org" {
  for_each = setunion(local.admin_org_roles, toset(["roles/orgpolicy.policyAdmin"]))

  org_id = data.google_organization.this.org_id
  role   = each.value
  member = "serviceAccount:${google_service_account.tofu_apply_org.email}"
}

resource "google_billing_account_iam_member" "tofu_apply_org_billing" {
  billing_account_id = data.google_billing_account.this.id
  role               = "roles/billing.admin"
  member             = "serviceAccount:${google_service_account.tofu_apply_org.email}"
}

resource "google_folder_iam_member" "tofu_apply_org_common" {
  for_each = local.admin_common_folder_roles

  folder = google_folder.environments["common"].name
  role   = each.value
  member = "serviceAccount:${google_service_account.tofu_apply_org.email}"
}

resource "google_folder_iam_member" "tofu_apply_org_environments" {
  for_each = {
    for pair in setproduct(local.app_environment_folders, toset(["roles/resourcemanager.folderIamAdmin"])) :
    "${pair[0]}/${pair[1]}" => {
      env  = pair[0]
      role = pair[1]
    }
  }

  folder = google_folder.environments[each.value.env].name
  role   = each.value.role
  member = "serviceAccount:${google_service_account.tofu_apply_org.email}"
}

# Prefix-conditioned state access: tofu-apply-org can ONLY touch state-* state objects.
resource "google_storage_bucket_iam_member" "tofu_apply_org_state" {
  bucket = google_storage_bucket.this.name
  role   = "roles/storage.objectAdmin"
  member = "serviceAccount:${google_service_account.tofu_apply_org.email}"

  condition {
    title       = "gcp-org-state-prefix-only"
    description = "Restrict org deployer SA to the state-* state prefix only."
    expression  = "resource.name.startsWith(\"projects/_/buckets/${google_storage_bucket.this.name}/objects/state-\")"
  }
}

output "platform_cicd_project_id" {
  description = "Dedicated platform-cicd project ID in common/ hosting Cloud Build triggers and deployer SAs."
  value       = google_project.platform_cicd.project_id
}

output "cicd_service_accounts" {
  description = "Keyless Cloud Build Service Account emails (plan + per-environment apply)."
  value = {
    tofu_plan       = google_service_account.tofu_plan.email
    tofu_apply_prod = google_service_account.tofu_apply_prod.email
    tofu_apply_org  = google_service_account.tofu_apply_org.email
  }
}
