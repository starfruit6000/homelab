# Adopt existing development projects released from 0-bootstrap without recreation,
# moving them cleanly into the development/ folder in-place.
import {
  to = google_project.existing["gcp-lab"]
  id = "gcp-lab-fa5b17f750b4da0a"
}

import {
  to = google_project.existing["gcp-lab-pl"]
  id = "gcp-lab-pl-fed059c83c5b8ef0"
}

locals {
  existing_projects = {
    gcp-lab = {
      project_id  = "gcp-lab-fa5b17f750b4da0a"
      environment = "development"
    }
    gcp-lab-pl = {
      project_id  = "gcp-lab-pl-fed059c83c5b8ef0"
      environment = "development"
    }
  }

  new_projects = {
    gcp-pumpkin = {
      environment = "production"
    }
  }
}

resource "google_project" "existing" {
  for_each = local.existing_projects

  name            = each.key
  project_id      = each.value.project_id
  folder_id       = local.folder_ids[each.value.environment]
  billing_account = local.billing_account
  deletion_policy = "DELETE"
}

resource "random_id" "new_projects" {
  for_each = local.new_projects

  byte_length = 8
}

resource "google_project" "new" {
  for_each = local.new_projects

  name            = each.key
  project_id      = "${each.key}-${random_id.new_projects[each.key].hex}"
  folder_id       = local.folder_ids[each.value.environment]
  billing_account = local.billing_account
  deletion_policy = "DELETE"
}

# Dedicated monthly budget scoped to the gcp-pumpkin production project.
resource "google_billing_budget" "pumpkin_monthly" {
  billing_account = local.billing_account
  display_name    = "gcp-pumpkin-monthly-budget"

  budget_filter {
    projects               = ["projects/${google_project.new["gcp-pumpkin"].number}"]
    credit_types_treatment = "INCLUDE_ALL_CREDITS"
  }

  amount {
    specified_amount {
      currency_code = local.billing_currency
      units         = tostring(var.pumpkin_monthly_budget_amount)
    }
  }

  threshold_rules {
    threshold_percent = 0.50
    spend_basis       = "CURRENT_SPEND"
  }

  threshold_rules {
    threshold_percent = 0.90
    spend_basis       = "CURRENT_SPEND"
  }

  threshold_rules {
    threshold_percent = 1.00
    spend_basis       = "CURRENT_SPEND"
  }

  threshold_rules {
    threshold_percent = 1.00
    spend_basis       = "FORECASTED_SPEND"
  }
}
