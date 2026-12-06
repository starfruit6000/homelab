# Organization-wide monthly spend guardrail (emails Billing Account Admins/Users).
resource "google_billing_budget" "org_monthly" {
  billing_account = data.google_billing_account.this.id
  display_name    = "org-monthly-budget"

  budget_filter {
    credit_types_treatment = "INCLUDE_ALL_CREDITS"
  }

  amount {
    specified_amount {
      currency_code = data.google_billing_account.this.currency_code
      units         = tostring(var.org_monthly_budget_amount)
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

  all_updates_rule {
    disable_default_iam_recipients = false
  }

  depends_on = [google_project_service.services["billingbudgets.googleapis.com"]]
}

# Dedicated monthly budget scoped to the gcp-pumpkin production project.
resource "google_billing_budget" "pumpkin_monthly" {
  billing_account = data.google_billing_account.this.id
  display_name    = "gcp-pumpkin-monthly-budget"

  budget_filter {
    projects               = ["projects/${google_project.projects["gcp-pumpkin"].number}"]
    credit_types_treatment = "INCLUDE_ALL_CREDITS"
  }

  amount {
    specified_amount {
      currency_code = data.google_billing_account.this.currency_code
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

  all_updates_rule {
    disable_default_iam_recipients = false
  }

  depends_on = [google_project_service.services["billingbudgets.googleapis.com"]]
}
