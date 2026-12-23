# Public Autopilot nodes so outbound traffic (e.g. Mojang session servers for
# online_mode = true) works at $0/mo idle with zero Cloud NAT; control plane
# stays DNS-endpoint-only.
resource "google_container_cluster" "gcp_pumpkin" {
  name                = "gcp-pumpkin"
  location            = local.default_region
  enable_autopilot    = true
  deletion_protection = false
  network             = google_compute_network.pumpkin.id
  subnetwork          = google_compute_subnetwork.gke.id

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
    enable_insecure_binding_system_authenticated   = false
    enable_insecure_binding_system_unauthenticated = false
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
    recurring_window {
      start_time = "2026-10-09T00:00:00Z"
      end_time   = "2026-10-09T04:00:00Z"
      recurrence = "FREQ=WEEKLY;BYDAY=MO,TU,WE,TH,FR,SA,SU"
    }
  }

  depends_on = [google_project_iam_member.gke_node_sa]
}
