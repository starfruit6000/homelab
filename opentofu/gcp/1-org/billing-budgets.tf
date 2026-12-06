# Organization-wide monthly spend guardrail (emails Billing Account Admins/Users).
resource "google_billing_budget" "org_monthly" {
  billing_account = local.billing_account
  display_name    = "org-monthly-budget"

  budget_filter {
    credit_types_treatment = "INCLUDE_ALL_CREDITS"
  }

  amount {
    specified_amount {
      currency_code = local.billing_currency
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
}
