resource "google_compute_network" "pumpkin" {
  name                     = "vpc-pumpkin"
  auto_create_subnetworks  = false
  enable_ula_internal_ipv6 = true
}

resource "google_compute_subnetwork" "gke" {
  name                     = "gke-pumpkin"
  region                   = local.default_region
  network                  = google_compute_network.pumpkin.id
  ip_cidr_range            = "10.6.137.0/24"
  stack_type               = "IPV4_IPV6"
  ipv6_access_type         = "INTERNAL"
  private_ip_google_access = true

  secondary_ip_range {
    range_name    = "pods"
    ip_cidr_range = "10.6.0.0/18"
  }

  secondary_ip_range {
    range_name    = "services"
    ip_cidr_range = "10.6.64.0/20"
  }
}

resource "google_compute_firewall" "minecraft_nodeport" {
  name                    = "vpc-pumpkin-allow-minecraft-nodeport"
  description             = "Allow Minecraft client traffic to the PumpkinMC NodePort on GKE nodes."
  network                 = google_compute_network.pumpkin.id
  direction               = "INGRESS"
  source_ranges           = ["0.0.0.0/0"]
  target_service_accounts = [google_service_account.gke_nodes.email]

  allow {
    protocol = "tcp"
    ports    = ["30565"]
  }
}
