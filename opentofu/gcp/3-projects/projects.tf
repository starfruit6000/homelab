module "projects" {
  source   = "terraform-google-modules/project-factory/google"
  version  = "~> 18.4"
  for_each = local.projects

  name              = each.key
  random_project_id = true
  org_id            = local.bootstrap.org_id
  folder_id         = local.org.folder_ids[each.value.folder]
  billing_account   = local.bootstrap.billing_account
  activate_apis     = each.value.activate_apis
  deletion_policy   = each.value.deletion_policy
  lien              = each.value.deletion_policy == "PREVENT"
}
