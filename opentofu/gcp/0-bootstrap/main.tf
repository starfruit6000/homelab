# Stage 0: Bootstrap (modeled after terraform-example-foundation/0-bootstrap)
# Owns: admin org/billing IAM, common/ folder, state project & bucket, platform-iam,
# platform-cicd, and keyless Cloud Build deployer Service Accounts.

data "google_billing_account" "this" {
  billing_account = "011357-BE8D2E-C2A718"
}

data "google_organization" "this" {
  organization = "388691868909"
}

locals {
  readonly_member = "user:${var.readonly_user}"
  admin_member    = "user:${var.admin_user}"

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
}

# =============================================================================
# 1. Admin Org & Billing Permissions (applied first so folder/project moves never race)
# =============================================================================

resource "google_organization_iam_member" "policy_admin" {
  org_id = data.google_organization.this.org_id
  role   = "roles/orgpolicy.policyAdmin"
  member = local.admin_member
}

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

# =============================================================================
# 2. Common Folder & Seed/State Project
# =============================================================================

resource "google_folder" "common" {
  display_name = "common"
  parent       = data.google_organization.this.name

  depends_on = [google_organization_iam_member.admin_org["roles/resourcemanager.folderAdmin"]]
}

resource "google_folder_iam_member" "admin_common" {
  for_each = local.admin_common_folder_roles

  folder = google_folder.common.name
  role   = each.value
  member = local.admin_member
}

resource "random_id" "state_project_suffix" {
  byte_length = 8
}

resource "google_project" "state" {
  name            = "state"
  project_id      = "state-${random_id.state_project_suffix.hex}"
  folder_id       = google_folder.common.folder_id
  billing_account = data.google_billing_account.this.id
  deletion_policy = "DELETE"

  depends_on = [google_organization_iam_member.admin_org["roles/resourcemanager.projectMover"]]
}

resource "google_project_service" "services" {
  for_each = toset([
    "cloudresourcemanager.googleapis.com",
    "storage.googleapis.com",
    "cloudlocationfinder.googleapis.com",
    "orgpolicy.googleapis.com",
    "cloudbilling.googleapis.com",
    "billingbudgets.googleapis.com",
  ])

  project = google_project.state.project_id
  service = each.value
}

resource "random_id" "state_bucket_suffix" {
  byte_length = 8
}

resource "google_storage_bucket" "this" {
  name                        = "state-${random_id.state_bucket_suffix.hex}"
  location                    = "europe-west10"
  project                     = google_project.state.project_id
  storage_class               = "STANDARD"
  uniform_bucket_level_access = true
  public_access_prevention    = "enforced"
  force_destroy               = false

  versioning {
    enabled = true
  }

  depends_on = [google_project_service.services]
}

# =============================================================================
# 3. Shared Platform Projects (platform-iam & platform-cicd in common/)
# =============================================================================

resource "random_id" "platform_iam_suffix" {
  byte_length = 8
}

resource "google_project" "platform_iam" {
  name            = "platform-iam"
  project_id      = "platform-iam-${random_id.platform_iam_suffix.hex}"
  folder_id       = google_folder.common.folder_id
  billing_account = data.google_billing_account.this.id
  deletion_policy = "DELETE"

  depends_on = [google_organization_iam_member.admin_org["roles/resourcemanager.projectCreator"]]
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

resource "google_project_iam_member" "readonly_quota_consumer" {
  project = google_project.platform_iam.project_id
  role    = "roles/serviceusage.serviceUsageConsumer"
  member  = local.readonly_member

  depends_on = [google_project_service.platform_iam["serviceusage.googleapis.com"]]
}

resource "random_id" "platform_cicd_suffix" {
  byte_length = 8
}

resource "google_project" "platform_cicd" {
  name            = "platform-cicd"
  project_id      = "platform-cicd-${random_id.platform_cicd_suffix.hex}"
  folder_id       = google_folder.common.folder_id
  billing_account = data.google_billing_account.this.id
  deletion_policy = "DELETE"

  depends_on = [google_organization_iam_member.admin_org["roles/resourcemanager.projectCreator"]]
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
# 4. Keyless Cloud Build Deployer Service Accounts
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
  description  = "Approval-gated deployer SA scoped exclusively to production/ and gcp-pumpkin state."

  depends_on = [google_project_service.platform_cicd["iam.googleapis.com"]]
}

resource "google_service_account" "tofu_apply_org" {
  project      = google_project.platform_cicd.project_id
  account_id   = "tofu-apply-org"
  display_name = "OpenTofu Apply (Org & Project Factory)"
  description  = "Approval-gated deployer SA for 1-org and 3-projects/project-factory."

  depends_on = [google_project_service.platform_cicd["iam.googleapis.com"]]
}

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

resource "google_project_iam_member" "cicd_readonly_builds_viewer" {
  project = google_project.platform_cicd.project_id
  role    = "roles/cloudbuild.builds.viewer"
  member  = local.readonly_member
}

resource "google_project_iam_member" "tofu_plan_trigger_runner" {
  project = google_project.platform_cicd.project_id
  role    = "roles/cloudbuild.builds.editor"
  member  = "serviceAccount:${google_service_account.tofu_plan.email}"
}

# State bucket access (read-only for tofu-plan, prefix-conditioned write for apply SAs)
resource "google_storage_bucket_iam_member" "tofu_plan_state_reader" {
  bucket = google_storage_bucket.this.name
  role   = "roles/storage.objectViewer"
  member = "serviceAccount:${google_service_account.tofu_plan.email}"
}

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

resource "google_storage_bucket_iam_member" "tofu_apply_org_state" {
  bucket = google_storage_bucket.this.name
  role   = "roles/storage.objectAdmin"
  member = "serviceAccount:${google_service_account.tofu_apply_org.email}"

  condition {
    title       = "org-and-factory-state-prefixes-only"
    description = "Restrict org deployer SA to 1-org and 3-projects state prefixes."
    expression  = "resource.name.startsWith(\"projects/_/buckets/${google_storage_bucket.this.name}/objects/1-org/\") || resource.name.startsWith(\"projects/_/buckets/${google_storage_bucket.this.name}/objects/3-projects/\")"
  }
}

# Org & common/ permissions for tofu-plan and tofu-apply-org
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

resource "google_folder_iam_member" "tofu_plan_common" {
  for_each = toset([
    "roles/browser",
    "roles/iam.securityReviewer",
    "roles/serviceusage.serviceUsageConsumer",
    "roles/serviceusage.serviceUsageViewer",
    "roles/storage.legacyBucketReader",
  ])

  folder = google_folder.common.name
  role   = each.value
  member = "serviceAccount:${google_service_account.tofu_plan.email}"
}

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

  folder = google_folder.common.name
  role   = each.value
  member = "serviceAccount:${google_service_account.tofu_apply_org.email}"
}
