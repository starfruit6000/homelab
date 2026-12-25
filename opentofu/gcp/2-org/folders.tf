module "folders" {
  source  = "terraform-google-modules/folders/google"
  version = "~> 5.0"

  parent              = "organizations/${local.bootstrap.org_id}"
  names               = ["production", "development"]
  deletion_protection = true
}
