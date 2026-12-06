# Stage 4: Project Factory (modeled after terraform-example-foundation/4-projects)
# Adopts existing development projects into development/, creates gcp-pumpkin in production/,
# attaches gcp-pumpkin as a Shared VPC Service Project to net-prod, and wires GKE Shared VPC IAM.

import {
  to = google_project.existing["gcp-lab"]
  id = "gcp-lab-fa5b17f750b4da0a"
}

import {
  to = google_project.existing["gcp-lab-pl"]
  id = "gcp-lab-pl-fed059c83c5b8ef0"
}

locals {
  existing_projects = {
    gcp-lab = {
      project_id  = "gcp-lab-fa5b17f750b4da0a"
      environment = "development"
    }
    gcp-lab-pl = {
      project_id  = "gcp-lab-pl-fed059c83c5b8ef0"
      environment = "development"
    }
  }

  new_projects = {
    gcp-pumpkin = {
      environment = "production"
    }
  }
}

resource "google_project" "existing" {
  for_each = local.existing_projects

  name            = each.key
  project_id      = each.value.project_id
  folder_id       = local.folder_ids[each.value.environment]
  billing_account = local.billing_account
  deletion_policy = "DELETE"
}

resource "random_id" "new_projects" {
  for_each = local.new_projects

  byte_length = 8
}

resource "google_project" "new" {
  for_each = local.new_projects

  name            = each.key
  project_id      = "${each.key}-${random_id.new_projects[each.key].hex}"
  folder_id       = local.folder_ids[each.value.environment]
  billing_account = local.billing_account
  deletion_policy = "DELETE"
}

# Enable Compute & GKE APIs on gcp-pumpkin here so the GKE Service Agent exists
# before Shared VPC cross-project IAM bindings are created below.
resource "google_project_service" "pumpkin_base_apis" {
  for_each = toset([
    "compute.googleapis.com",
    "container.googleapis.com",
  ])

  project = google_project.new["gcp-pumpkin"].project_id
  service = each.value
}

# Attach gcp-pumpkin as a Shared VPC Service Project to net-prod (from 3-networks).
resource "google_compute_shared_vpc_service_project" "pumpkin" {
  host_project    = local.prod_host_project_id
  service_project = google_project.new["gcp-pumpkin"].project_id

  depends_on = [google_project_service.pumpkin_base_apis["compute.googleapis.com"]]
}

# =============================================================================
# Shared VPC IAM for GKE Autopilot in gcp-pumpkin (Host Project: net-prod)
# =============================================================================

locals {
  pumpkin_gke_sa       = "serviceAccount:service-${google_project.new["gcp-pumpkin"].number}@container-engine-robot.iam.gserviceaccount.com"
  pumpkin_cloud_api_sa = "serviceAccount:${google_project.new["gcp-pumpkin"].number}@cloudservices.gserviceaccount.com"
}

resource "google_project_iam_member" "pumpkin_gke_host_agent_user" {
  project = local.prod_host_project_id
  role    = "roles/container.hostServiceAgentUser"
  member  = local.pumpkin_gke_sa

  depends_on = [
    google_compute_shared_vpc_service_project.pumpkin,
    google_project_service.pumpkin_base_apis["container.googleapis.com"],
  ]
}

resource "google_project_iam_member" "pumpkin_gke_security_admin" {
  project = local.prod_host_project_id
  role    = "roles/compute.securityAdmin"
  member  = local.pumpkin_gke_sa

  depends_on = [
    google_compute_shared_vpc_service_project.pumpkin,
    google_project_service.pumpkin_base_apis["container.googleapis.com"],
  ]
}

resource "google_compute_subnetwork_iam_member" "pumpkin_subnet_users" {
  for_each = {
    gke_robot       = local.pumpkin_gke_sa
    cloud_apis      = local.pumpkin_cloud_api_sa
    tofu_apply_prod = "serviceAccount:${local.tofu_apply_prod}"
    admin_user      = "user:${local.admin_user}"
  }

  project    = local.prod_host_project_id
  region     = local.prod_gke_subnet_region
  subnetwork = local.prod_gke_subnet_name
  role       = "roles/compute.networkUser"
  member     = each.value

  depends_on = [
    google_compute_shared_vpc_service_project.pumpkin,
    google_project_service.pumpkin_base_apis["container.googleapis.com"],
  ]
}

# Dedicated monthly budget scoped to the gcp-pumpkin production project.
resource "google_billing_budget" "pumpkin_monthly" {
  billing_account = local.billing_account
  display_name    = "gcp-pumpkin-monthly-budget"

  budget_filter {
    projects               = ["projects/${google_project.new["gcp-pumpkin"].number}"]
    credit_types_treatment = "INCLUDE_ALL_CREDITS"
  }

  amount {
    specified_amount {
      currency_code = local.billing_currency
      units         = tostring(var.pumpkin_monthly_budget_amount)
    }
  }

  threshold_rules {
    threshold_percent = 0.50
    spend_basis       = "CURRENT_SPEND"
  }

  threshold_rules {
    threshold_percent = 0.90
    spend_basis       = "CURRENT_SPEND"
  }

  threshold_rules {
    threshold_percent = 1.00
    spend_basis       = "CURRENT_SPEND"
  }

  threshold_rules {
    threshold_percent = 1.00
    spend_basis       = "FORECASTED_SPEND"
  }
}
