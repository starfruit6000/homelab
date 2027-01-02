output "default_region" {
  value = local.bootstrap.default_region
}

output "projects" {
  value = {
    for k, m in module.projects : k => {
      project_id            = m.project_id
      project_number        = m.project_number
      service_account_email = m.service_account_email
    }
  }
}

output "gcp_dns_zone" {
  value = {
    project      = google_dns_managed_zone.gcp.project
    name         = google_dns_managed_zone.gcp.name
    dns_name     = google_dns_managed_zone.gcp.dns_name
    name_servers = google_dns_managed_zone.gcp.name_servers
  }
}

output "pumpkin_dns_sync_sa" {
  value = {
    id    = google_service_account.pumpkin_dns_sync.id
    name  = google_service_account.pumpkin_dns_sync.name
    email = google_service_account.pumpkin_dns_sync.email
  }
}
