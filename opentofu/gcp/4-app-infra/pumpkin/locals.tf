locals {
  project          = data.terraform_remote_state.projects.outputs.projects["pumpkin"]
  dns_zone         = data.terraform_remote_state.projects.outputs.gcp_dns_zone
  dns_writer_sa    = data.terraform_remote_state.projects.outputs.project_dns_writers["pumpkin"]
  default_region   = "europe-west3"
  group_org_admins = "gcp-organization-admins@michalek.sh"
}
