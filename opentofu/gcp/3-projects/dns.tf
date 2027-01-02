resource "google_dns_managed_zone" "gcp" {
  project     = local.bootstrap.seed_project_id
  name        = "gcp-michalek-sh"
  dns_name    = "${local.gcp_dns_domain}."
  description = "Public Cloud DNS zone delegated from Cloudflare for GCP workloads."
  visibility  = "public"
}

resource "google_dns_managed_zone" "project_zones" {
  for_each = local.project_dns_subdomains

  project     = local.bootstrap.seed_project_id
  name        = replace(each.value, ".", "-")
  dns_name    = "${each.value}."
  description = "Public Cloud DNS child zone delegated from ${local.gcp_dns_domain} for ${each.key}."
  visibility  = "public"
}

resource "google_dns_record_set" "project_zone_delegations" {
  for_each = local.project_dns_subdomains

  project      = google_dns_managed_zone.gcp.project
  managed_zone = google_dns_managed_zone.gcp.name
  name         = google_dns_managed_zone.project_zones[each.key].dns_name
  type         = "NS"
  ttl          = 300
  rrdatas      = google_dns_managed_zone.project_zones[each.key].name_servers
}

resource "google_project_iam_custom_role" "dns_record_set_editor" {
  project     = local.bootstrap.seed_project_id
  role_id     = "dnsRecordSetEditor"
  title       = "Cloud DNS Record Set Editor"
  description = "Allows managing DNS resource record sets within a managed zone without modifying zone settings or IAM policies."
  permissions = [
    "dns.changes.create",
    "dns.changes.get",
    "dns.changes.list",
    "dns.managedZones.get",
    "dns.resourceRecordSets.create",
    "dns.resourceRecordSets.delete",
    "dns.resourceRecordSets.get",
    "dns.resourceRecordSets.list",
    "dns.resourceRecordSets.update",
  ]
}

resource "google_project_iam_custom_role" "dns_zone_iam_delegator" {
  project     = local.bootstrap.seed_project_id
  role_id     = "dnsZoneIamDelegator"
  title       = "Cloud DNS Zone IAM Delegator"
  description = "Allows delegated role grants on a Cloud DNS managed zone when paired with an IAM condition."
  permissions = [
    "dns.managedZones.getIamPolicy",
    "dns.managedZones.setIamPolicy",
  ]
}

resource "google_dns_managed_zone_iam_member" "project_zone_editors" {
  for_each = local.project_dns_subdomains

  project      = google_dns_managed_zone.project_zones[each.key].project
  managed_zone = google_dns_managed_zone.project_zones[each.key].name
  role         = google_project_iam_custom_role.dns_record_set_editor.name
  member       = "serviceAccount:${module.projects[each.key].service_account_email}"
}

resource "google_project_iam_member" "project_dns_iam_delegators" {
  for_each = local.project_dns_subdomains

  project = google_dns_managed_zone.project_zones[each.key].project
  role    = google_project_iam_custom_role.dns_zone_iam_delegator.name
  member  = "serviceAccount:${module.projects[each.key].service_account_email}"

  condition {
    title       = "${each.key}-dns-iam-delegator"
    description = "Allow ${each.key} deployer SA to grant only dnsRecordSetEditor on its own ${each.value} managed zone."
    expression  = "resource.type == 'dns.googleapis.com/ManagedZone' && (resource.name.endsWith('/managedZones/${google_dns_managed_zone.project_zones[each.key].managed_zone_id}') || resource.name.endsWith('/managedZones/${google_dns_managed_zone.project_zones[each.key].name}')) && api.getAttribute('iam.googleapis.com/modifiedGrantsByRole', []).hasOnly(['${google_project_iam_custom_role.dns_record_set_editor.name}'])"
  }
}
