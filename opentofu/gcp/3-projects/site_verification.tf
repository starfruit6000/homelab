data "google_site_verification_token" "gcp" {
  provider = google.siteverification

  type                = "INET_DOMAIN"
  identifier          = local.gcp_dns_domain
  verification_method = "DNS_TXT"
}

resource "google_dns_record_set" "gcp_site_verification" {
  project      = google_dns_managed_zone.gcp.project
  managed_zone = google_dns_managed_zone.gcp.name
  name         = google_dns_managed_zone.gcp.dns_name
  type         = "TXT"
  ttl          = 300
  rrdatas      = ["\"${data.google_site_verification_token.gcp.token}\""]
}

data "google_site_verification_token" "project_subdomains" {
  provider = google.siteverification
  for_each = local.project_dns_subdomains

  type                = "INET_DOMAIN"
  identifier          = each.value
  verification_method = "DNS_TXT"
}

resource "google_dns_record_set" "project_site_verification" {
  for_each = local.project_dns_subdomains

  project      = google_dns_managed_zone.gcp.project
  managed_zone = google_dns_managed_zone.gcp.name
  name         = "${each.value}."
  type         = "TXT"
  ttl          = 300
  rrdatas      = ["\"${data.google_site_verification_token.project_subdomains[each.key].token}\""]
}

resource "time_sleep" "site_verification_dns_propagation" {
  create_duration = "30s"

  depends_on = [
    google_dns_record_set.gcp_site_verification,
    google_dns_record_set.project_site_verification,
  ]
}

resource "google_site_verification_web_resource" "gcp" {
  provider = google.siteverification

  site {
    type       = data.google_site_verification_token.gcp.type
    identifier = data.google_site_verification_token.gcp.identifier
  }

  verification_method = data.google_site_verification_token.gcp.verification_method

  depends_on = [time_sleep.site_verification_dns_propagation]
}

resource "google_site_verification_web_resource" "project_subdomains" {
  provider = google.siteverification
  for_each = local.project_dns_subdomains

  site {
    type       = data.google_site_verification_token.project_subdomains[each.key].type
    identifier = data.google_site_verification_token.project_subdomains[each.key].identifier
  }

  verification_method = data.google_site_verification_token.project_subdomains[each.key].verification_method

  depends_on = [time_sleep.site_verification_dns_propagation]
}

resource "google_site_verification_owner" "project_deployers" {
  provider = google.siteverification
  for_each = local.project_dns_subdomains

  web_resource_id = google_site_verification_web_resource.project_subdomains[each.key].id
  email           = module.projects[each.key].service_account_email
}
