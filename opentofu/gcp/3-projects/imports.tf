# Adopt the existing pumpkin-dns-sync service account previously created in
# 4-app-infra/pumpkin (paired with a removed block there) so 3-projects owns
# it before granting Cloud DNS managed-zone IAM. Remove after apply.
import {
  to = google_service_account.pumpkin_dns_sync
  id = "projects/${module.projects["pumpkin"].project_id}/serviceAccounts/pumpkin-dns-sync@${module.projects["pumpkin"].project_id}.iam.gserviceaccount.com"
}
