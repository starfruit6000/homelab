resource "google_gke_backup_backup_plan" "pumpkin_daily" {
  name        = "pumpkin-daily"
  project     = var.project_id
  location    = var.region
  cluster     = google_container_cluster.gcp_pumpkin.id
  description = "Daily backups of PumpkinMC configuration and persistent world data"

  backup_config {
    include_volume_data = true
    include_secrets     = true

    selected_namespaces {
      namespaces = ["gcp-pumpkin"]
    }
  }

  backup_schedule {
    cron_schedule = "0 3 * * *"
    paused        = false
  }

  retention_policy {
    backup_retain_days = 7
  }

  depends_on = [google_project_service.this["gkebackup.googleapis.com"]]
}
