# Org-level metadata read roles for gorgonzola5000x@gmail.com.
# Environment folder IAM lives in 2-environments/envs/{development,testing,production}/.
locals {
  readonly_org_roles = toset([
    "roles/browser",
    "roles/orgpolicy.policyViewer",
  ])
}

resource "google_organization_iam_member" "readonly_org" {
  for_each = local.readonly_org_roles

  org_id = local.org_id
  role   = each.value
  member = local.readonly_member
}
