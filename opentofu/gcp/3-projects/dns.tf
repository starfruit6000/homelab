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

locals {
  project_dns_editors = merge([
    for project_key, subdomain in local.project_dns_subdomains : {
      "${project_key}/deployer" = {
        project_key = project_key
        subdomain   = subdomain
        member      = "serviceAccount:${module.projects[project_key].service_account_email}"
      }
      "${project_key}/dns-writer" = {
        project_key = project_key
        subdomain   = subdomain
        member      = "serviceAccount:${google_service_account.project_dns_writers[project_key].email}"
      }
    }
  ]...)
}

resource "google_dns_managed_zone_iam_member" "project_subdomain_editors" {
  for_each = local.project_dns_editors

  project      = google_dns_managed_zone.gcp.project
  managed_zone = google_dns_managed_zone.gcp.name
  role         = google_project_iam_custom_role.dns_record_set_editor.name
  member       = each.value.member

  condition {
    title       = "${each.value.project_key}-subdomain-dns"
    description = "Restrict ${each.value.project_key} DNS SAs to ${each.value.subdomain} and its subdomains."
    expression  = "(resource.type == 'dns.googleapis.com/ResourceRecordSet' && (resource.name.extract('/rrsets/{name}/') == '${each.value.subdomain}.' || resource.name.extract('/rrsets/{name}/').endsWith('.${each.value.subdomain}.'))) || resource.type != 'dns.googleapis.com/ResourceRecordSet'"
  }
}
