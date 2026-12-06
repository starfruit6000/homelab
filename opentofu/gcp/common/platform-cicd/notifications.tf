# Cloud Build automatically publishes build state changes to the `cloud-builds` topic.
# This filtered subscription captures only PENDING builds waiting for phone 2SV approval,
# ready to connect to any notifier (Cloud Run -> ntfy/Pushover/Telegram/email) later.
resource "google_pubsub_topic" "cloud_builds" {
  project = var.project_id
  name    = "cloud-builds"
}

resource "google_pubsub_subscription" "pending_approvals" {
  project = var.project_id
  name    = "cloud-builds-pending-approvals"
  topic   = google_pubsub_topic.cloud_builds.id

  filter                     = "attributes.status = \"PENDING\""
  message_retention_duration = "86400s"
  retain_acked_messages      = false
}
