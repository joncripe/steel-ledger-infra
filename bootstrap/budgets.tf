# See docs/gotchas.md

data "aws_ssm_parameter" "budget_alert_email" {
  name = var.budget_alert_email_parameter
}

locals {
  budget_emails = [data.aws_ssm_parameter.budget_alert_email.value]
}

resource "aws_budgets_budget" "monthly" {
  name         = "steel-ledger-monthly"
  budget_type  = "COST"
  limit_amount = format("%.1f", var.monthly_budget_usd)
  limit_unit   = "USD"
  time_unit    = "MONTHLY"

  # Early warning
  notification {
    comparison_operator        = "GREATER_THAN"
    threshold                  = 80
    threshold_type             = "PERCENTAGE"
    notification_type          = "ACTUAL"
    subscriber_email_addresses = local.budget_emails
  }

  # Forecast
  notification {
    comparison_operator        = "GREATER_THAN"
    threshold                  = 100
    threshold_type             = "PERCENTAGE"
    notification_type          = "FORECASTED"
    subscriber_email_addresses = local.budget_emails
  }

  # Over budget
  notification {
    comparison_operator        = "GREATER_THAN"
    threshold                  = 100
    threshold_type             = "PERCENTAGE"
    notification_type          = "ACTUAL"
    subscriber_email_addresses = local.budget_emails
  }

  tags = {
    Project   = "steel-ledger"
    ManagedBy = "terraform"
  }
}
