module "org_policy_boolean" {
  source   = "terraform-google-modules/org-policy/google//modules/org_policy_v2"
  version  = "~> 7.0"
  for_each = local.boolean_org_policies

  policy_root    = "organization"
  policy_root_id = local.bootstrap.org_id
  constraint     = each.value
  policy_type    = "boolean"

  rules = [
    {
      enforcement = true
    }
  ]
}

module "org_policy_list" {
  source   = "terraform-google-modules/org-policy/google//modules/org_policy_v2"
  version  = "~> 7.0"
  for_each = local.list_org_policies

  policy_root    = "organization"
  policy_root_id = local.bootstrap.org_id
  constraint     = each.key
  policy_type    = "list"

  rules = [
    {
      enforcement = null
      allow       = each.value.allow
      deny        = each.value.deny
    }
  ]
}
