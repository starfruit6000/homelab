# VPC, subnet, Cloud Router, and Cloud NAT are managed centrally in 3-networks (Shared VPC).
# Only the app-specific external LoadBalancer static IP lives in the service project.
resource "google_compute_address" "pumpkin_minecraft" {
  project      = var.project_id
  name         = "pumpkin-minecraft"
  region       = var.region
  address_type = "EXTERNAL"
  network_tier = "PREMIUM"
}
