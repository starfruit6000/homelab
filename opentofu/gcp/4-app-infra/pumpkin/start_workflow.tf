resource "google_service_account" "pumpkin_start" {
  account_id   = "pumpkin-start"
  display_name = "Pumpkin Scale-from-Zero Cloud Workflow"
}

resource "google_project_iam_member" "pumpkin_start_roles" {
  for_each = toset([
    "roles/container.clusterViewer",
    "roles/logging.logWriter",
  ])

  project = local.project.project_id
  role    = each.value
  member  = "serviceAccount:${google_service_account.pumpkin_start.email}"
}

resource "google_service_account_iam_member" "pumpkin_start_token_creator" {
  service_account_id = google_service_account.pumpkin_start.name
  role               = "roles/iam.serviceAccountTokenCreator"
  member             = "serviceAccount:${google_service_account.pumpkin_start.email}"
}

resource "google_workflows_workflow" "pumpkin_start" {
  name                = "pumpkin-start"
  region              = local.default_region
  service_account     = google_service_account.pumpkin_start.id
  deletion_protection = false
  call_log_level      = "LOG_ERRORS_ONLY"

  user_env_vars = {
    CLUSTER_DNS_ENDPOINT = google_container_cluster.gcp_pumpkin.control_plane_endpoints_config[0].dns_endpoint_config[0].endpoint
    WORKFLOW_SA_EMAIL    = google_service_account.pumpkin_start.email
  }

  source_contents = file("${path.module}/start_workflow.yaml")

  depends_on = [
    google_project_iam_member.pumpkin_start_roles,
    google_service_account_iam_member.pumpkin_start_token_creator,
  ]
}
