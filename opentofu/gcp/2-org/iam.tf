resource "google_organization_iam_member" "developers" {
  for_each = local.developer_org_roles

  org_id = local.bootstrap.org_id
  role   = each.value
  member = "group:${local.group_developers}"
}
