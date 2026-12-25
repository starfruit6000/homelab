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
