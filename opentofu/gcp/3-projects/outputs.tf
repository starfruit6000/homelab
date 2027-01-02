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

output "project_dns_zones" {
  value = {
    for k, z in google_dns_managed_zone.project_zones : k => {
      project                = z.project
      name                   = z.name
      dns_name               = z.dns_name
      name_servers           = z.name_servers
      record_set_editor_role = google_project_iam_custom_role.dns_record_set_editor.name
    }
  }
}
