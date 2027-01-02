resource "google_dns_managed_zone" "gcp" {
  project     = local.bootstrap.seed_project_id
  name        = "gcp-michalek-sh"
  dns_name    = "${local.gcp_dns_domain}."
  description = "Public Cloud DNS zone delegated from Cloudflare for GCP workloads."
  visibility  = "public"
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

resource "google_service_account" "project_dns_writers" {
  for_each = local.project_dns_subdomains

  project      = module.projects[each.key].project_id
  account_id   = "dns-writer"
  display_name = "Subdomain Cloud DNS record writer for ${each.value}"
}

resource "google_dns_managed_zone_iam_member" "project_subdomain_editors" {
  for_each = local.project_dns_subdomains

  project      = google_dns_managed_zone.gcp.project
  managed_zone = google_dns_managed_zone.gcp.name
  role         = google_project_iam_custom_role.dns_record_set_editor.name
  member       = "serviceAccount:${module.projects[each.key].service_account_email}"

  condition {
    title       = "${each.key}-subdomain-dns"
    description = "Restrict ${each.key} deployer SA to ${each.value} and its subdomains."
    expression  = "(resource.type == 'dns.googleapis.com/ResourceRecordSet' && (resource.name.extract('/rrsets/{name}/') == '${each.value}.' || resource.name.extract('/rrsets/{name}/').endsWith('.${each.value}.'))) || resource.type != 'dns.googleapis.com/ResourceRecordSet'"
  }
}

resource "google_dns_managed_zone_iam_member" "project_dns_writers" {
  for_each = local.project_dns_subdomains

  project      = google_dns_managed_zone.gcp.project
  managed_zone = google_dns_managed_zone.gcp.name
  role         = google_project_iam_custom_role.dns_record_set_editor.name
  member       = "serviceAccount:${google_service_account.project_dns_writers[each.key].email}"

  condition {
    title       = "${each.key}-dns-writer"
    description = "Restrict ${each.key} runtime DNS writer SA to ${each.value} and its subdomains."
    expression  = "(resource.type == 'dns.googleapis.com/ResourceRecordSet' && (resource.name.extract('/rrsets/{name}/') == '${each.value}.' || resource.name.extract('/rrsets/{name}/').endsWith('.${each.value}.'))) || resource.type != 'dns.googleapis.com/ResourceRecordSet'"
  }
}
