resource "google_service_account" "gke_nodes" {
  account_id   = "gke-pumpkin-nodes"
  display_name = "GKE Autopilot nodes for gcp-pumpkin"
}

resource "google_project_iam_member" "gke_node_sa" {
  project = local.project.project_id
  role    = "roles/container.defaultNodeServiceAccount"
  member  = "serviceAccount:${google_service_account.gke_nodes.email}"
}

resource "google_project_iam_member" "org_admins_gke_admin" {
  project = local.project.project_id
  role    = "roles/container.admin"
  member  = "group:${local.group_org_admins}"
}

resource "google_container_cluster" "gcp_pumpkin" {
  name                = "gcp-pumpkin"
  location            = local.default_region
  enable_autopilot    = true
  deletion_protection = false

  network    = google_compute_network.pumpkin.id
  subnetwork = google_compute_subnetwork.gke.id

  control_plane_endpoints_config {
    dns_endpoint_config {
      allow_external_traffic = true
    }

    ip_endpoints_config {
      enabled = false
    }
  }

  ip_allocation_policy {
    cluster_secondary_range_name  = "pods"
    services_secondary_range_name = "services"
    stack_type                    = "IPV4_IPV6"
  }

  addons_config {
    gce_persistent_disk_csi_driver_config {
      enabled = true
    }

    http_load_balancing {
      disabled = false
    }
  }

  workload_identity_config {
    workload_pool = "${local.project.project_id}.svc.id.goog"
  }

  release_channel {
    channel = "RAPID"
  }

  monitoring_config {
    enable_components = ["SYSTEM_COMPONENTS"]

    managed_prometheus {
      enabled = true
    }
  }

  logging_config {
    enable_components = ["SYSTEM_COMPONENTS", "WORKLOADS"]
  }

  rbac_binding_config {
    enable_insecure_binding_system_unauthenticated = false
    enable_insecure_binding_system_authenticated   = false
  }

  master_auth {
    client_certificate_config {
      issue_client_certificate = false
    }
  }

  service_external_ips_config {
    enabled = false
  }

  maintenance_policy {
    daily_maintenance_window {
      start_time = "02:00"
    }
  }

  cluster_autoscaling {
    auto_provisioning_defaults {
      service_account = google_service_account.gke_nodes.email
    }
  }

  depends_on = [google_project_iam_member.gke_node_sa]
}
