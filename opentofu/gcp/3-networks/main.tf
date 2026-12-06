# Stage 3: Networks (Shared VPC — modeled after terraform-example-foundation/3-networks-svpc)
# Creates the production Shared VPC Host Project (`net-prod`), VPC, dual-stack GKE subnet
# (nodes/pods/services), Cloud Router, and Cloud NAT shared by production service projects.

resource "random_id" "net_prod_suffix" {
  byte_length = 8
}

resource "google_project" "net_prod" {
  name            = "net-prod"
  project_id      = "net-prod-${random_id.net_prod_suffix.hex}"
  folder_id       = local.prod_folder_id
  billing_account = local.billing_account
  deletion_policy = "DELETE"
}

resource "google_project_service" "net_prod" {
  for_each = toset([
    "compute.googleapis.com",
    "container.googleapis.com",
    "dns.googleapis.com",
    "servicenetworking.googleapis.com",
  ])

  project = google_project.net_prod.project_id
  service = each.value
}

# Enable Shared VPC Host mode on net-prod (requires roles/compute.xpnAdmin from 0-bootstrap).
resource "google_compute_shared_vpc_host_project" "prod" {
  project = google_project.net_prod.project_id

  depends_on = [google_project_service.net_prod["compute.googleapis.com"]]
}

resource "google_compute_network" "prod" {
  project                  = google_project.net_prod.project_id
  name                     = "vpc-prod"
  auto_create_subnetworks  = false
  enable_ula_internal_ipv6 = true

  depends_on = [google_compute_shared_vpc_host_project.prod]
}

resource "google_compute_subnetwork" "gke_eu_west3" {
  project                  = google_project.net_prod.project_id
  name                     = "gke-eu-west3"
  region                   = var.region
  network                  = google_compute_network.prod.id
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

resource "google_compute_router" "nat_eu_west3" {
  project = google_project.net_prod.project_id
  name    = "router-eu-west3"
  region  = var.region
  network = google_compute_network.prod.id
}

resource "google_compute_router_nat" "nat_eu_west3" {
  project                            = google_project.net_prod.project_id
  name                               = "nat-eu-west3"
  router                             = google_compute_router.nat_eu_west3.name
  region                             = var.region
  nat_ip_allocate_option             = "AUTO_ONLY"
  source_subnetwork_ip_ranges_to_nat = "LIST_OF_SUBNETWORKS"

  subnetwork {
    name                    = google_compute_subnetwork.gke_eu_west3.id
    source_ip_ranges_to_nat = ["ALL_IP_RANGES"]
  }
}
