locals {
  project          = data.terraform_remote_state.projects.outputs.projects["pumpkin"]
  dns_zone         = data.terraform_remote_state.projects.outputs.gcp_dns_zone
  dns_sync_sa      = data.terraform_remote_state.projects.outputs.pumpkin_dns_sync_sa
  default_region   = "europe-west3"
  group_org_admins = "gcp-organization-admins@michalek.sh"
}
