# Account-wide monthly budget. $1,000 is a ceiling, not a target.
# The existing labconf-monthly budget is left alone.
resource "aws_budgets_budget" "cert_monthly" {
  name         = "cert-monthly"
  budget_type  = "COST"
  limit_amount = "1000"
  limit_unit   = "USD"
  time_unit    = "MONTHLY"

  notification {
    notification_type          = "ACTUAL"
    comparison_operator        = "GREATER_THAN"
    threshold_type             = "ABSOLUTE_VALUE"
    threshold                  = 500
    subscriber_email_addresses = [var.budget_email]
  }

  notification {
    notification_type          = "ACTUAL"
    comparison_operator        = "GREATER_THAN"
    threshold_type             = "ABSOLUTE_VALUE"
    threshold                  = 800
    subscriber_email_addresses = [var.budget_email]
  }

  notification {
    notification_type          = "FORECASTED"
    comparison_operator        = "GREATER_THAN"
    threshold_type             = "ABSOLUTE_VALUE"
    threshold                  = 950
    subscriber_email_addresses = [var.budget_email]
  }
}
