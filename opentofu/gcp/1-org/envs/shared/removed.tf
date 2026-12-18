# Cleanly release environment folders and folder-level IAM bindings (now owned by
# 2-environments/envs/{development,testing,production}/) without destroying anything in GCP.

removed {
  from = google_folder.environments
  lifecycle {
    destroy = false
  }
}

removed {
  from = google_folder_iam_member.readonly_environments
  lifecycle {
    destroy = false
  }
}

removed {
  from = google_folder_iam_member.admin_environments
  lifecycle {
    destroy = false
  }
}

removed {
  from = google_folder_iam_member.tofu_plan_production
  lifecycle {
    destroy = false
  }
}

removed {
  from = google_folder_iam_member.tofu_apply_prod
  lifecycle {
    destroy = false
  }
}

removed {
  from = google_folder_iam_member.tofu_apply_org_environments
  lifecycle {
    destroy = false
  }
}
