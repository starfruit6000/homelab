# Firestore Native database (Always Free tier in europe-west10) storing private
# per-player authorization documents under players/<lowercase-email>
# ({ "enabled": true }) so no player emails are ever committed to git or state.
resource "google_firestore_database" "default" {
  project                 = local.project.project_id
  name                    = "(default)"
  location_id             = local.default_region
  type                    = "FIRESTORE_NATIVE"
  delete_protection_state = "DELETE_PROTECTION_DISABLED"
}

resource "google_project_iam_member" "pumpkin_manager_datastore_viewer" {
  project = local.project.project_id
  role    = "roles/datastore.viewer"
  member  = "serviceAccount:${google_service_account.pumpkin_manager.email}"
}
