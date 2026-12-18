locals {
  readonly_roles = toset([
    "roles/cloudasset.viewer",
    "roles/compute.viewer",
    "roles/container.viewer",
    "roles/monitoring.viewer",
    "roles/logging.viewer",
    "roles/iam.securityReviewer",
    "roles/serviceusage.serviceUsageConsumer",
    "roles/mcp.toolUser",
  ])

  admin_roles = toset([
    "roles/editor",
    "roles/resourcemanager.projectIamAdmin",
    "roles/secretmanager.admin",
    "roles/gkebackup.admin",
  ])

  tofu_apply_org_roles = toset([
    "roles/resourcemanager.folderIamAdmin",
    "roles/resourcemanager.projectIamAdmin",
    "roles/compute.networkAdmin",
    "roles/serviceusage.serviceUsageAdmin",
  ])

  tofu_plan_roles = var.tofu_plan_sa != "" ? toset([
    "roles/compute.viewer",
    "roles/container.viewer",
    "roles/gkebackup.viewer",
    "roles/iam.securityReviewer",
    "roles/secretmanager.viewer",
    "roles/serviceusage.serviceUsageConsumer",
    "roles/serviceusage.serviceUsageViewer",
  ]) : toset([])

  tofu_apply_env_roles = var.tofu_apply_env_sa != "" ? local.admin_roles : toset([])
}

resource "google_folder" "env" {
  display_name = var.env
  parent       = var.org_name
}

resource "google_folder_iam_member" "readonly" {
  for_each = local.readonly_roles

  folder = google_folder.env.name
  role   = each.value
  member = "user:${var.readonly_user}"
}

resource "google_folder_iam_member" "admin" {
  for_each = local.admin_roles

  folder = google_folder.env.name
  role   = each.value
  member = "user:${var.admin_user}"
}

resource "google_folder_iam_member" "tofu_apply_org" {
  for_each = local.tofu_apply_org_roles

  folder = google_folder.env.name
  role   = each.value
  member = "serviceAccount:${var.tofu_apply_org_sa}"
}

resource "google_folder_iam_member" "tofu_plan" {
  for_each = local.tofu_plan_roles

  folder = google_folder.env.name
  role   = each.value
  member = "serviceAccount:${var.tofu_plan_sa}"
}

resource "google_folder_iam_member" "tofu_apply_env" {
  for_each = local.tofu_apply_env_roles

  folder = google_folder.env.name
  role   = each.value
  member = "serviceAccount:${var.tofu_apply_env_sa}"
}
