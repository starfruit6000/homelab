# Cleanly release pre-existing org policies (now managed in 1-org/) and workload
# projects (now managed in 3-projects/project-factory/) from 0-bootstrap state
# without destroying anything in GCP.

removed {
  from = google_org_policy_policy.skip_default_network_creation
  lifecycle {
    destroy = false
  }
}

removed {
  from = google_org_policy_custom_constraint.skip_auto_create_subnets
  lifecycle {
    destroy = false
  }
}

removed {
  from = google_org_policy_policy.skip_auto_create_subnets
  lifecycle {
    destroy = false
  }
}

removed {
  from = random_id.projects
  lifecycle {
    destroy = false
  }
}

removed {
  from = google_project.projects
  lifecycle {
    destroy = false
  }
}

# Avoid API-disable ordering races while deleting the retired platform-cicd project.
removed {
  from = google_project_service.platform_cicd
  lifecycle {
    destroy = false
  }
}
