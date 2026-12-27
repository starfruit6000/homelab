locals {
  project          = data.terraform_remote_state.projects.outputs.projects["pumpkin"]
  default_region   = "europe-west3"
  group_org_admins = "gcp-organization-admins@michalek.sh"
}
