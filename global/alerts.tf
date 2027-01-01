# Alarms from every environment go to one topic, so one address is confirmed once. Each
# alarm's name says which environment it is about.
resource "aws_sns_topic" "alarms" {
  name = "sangh-alarms"
}

# AWS sends a confirmation email first. Until its link is clicked, no alarm arrives.
resource "aws_sns_topic_subscription" "email" {
  topic_arn = aws_sns_topic.alarms.arn
  protocol  = "email"
  endpoint  = var.alert_email
}

# Budget emails go straight to the address, so they need no confirmation. The budget
# covers the whole AWS account, including anything in it that is not ours. It only warns,
# hours late, and stops nothing: `make stop` does that.
resource "aws_budgets_budget" "monthly" {
  name         = "sangh-monthly"
  budget_type  = "COST"
  time_unit    = "MONTHLY"
  limit_amount = tostring(var.monthly_budget_usd)
  limit_unit   = "USD"

  cost_types {
    include_credit = false # credits would hide real spending
    include_refund = false
  }

  dynamic "notification" {
    for_each = {
      "80% spent"     = { type = "ACTUAL", percent = 80 }
      "100% spent"    = { type = "ACTUAL", percent = 100 }
      "100% expected" = { type = "FORECASTED", percent = 100 } # needs some weeks of history first
    }

    content {
      comparison_operator        = "GREATER_THAN"
      threshold                  = notification.value.percent
      threshold_type             = "PERCENTAGE"
      notification_type          = notification.value.type
      subscriber_email_addresses = [var.alert_email]
    }
  }
}

# The metrics below exist once per account, not per environment. CloudWatch gives 10
# alarm metrics free and counts each metric an alarm reads: 3 here and 6 in staging.

resource "aws_cloudwatch_metric_alarm" "throttles" {
  alarm_name        = "sangh-throttles"
  alarm_description = "Lambda refused to start a function. Runbook: ${local.runbooks}/throttles.md"

  # Without a function name, this counts every function in the region.
  namespace           = "AWS/Lambda"
  metric_name         = "Throttles"
  statistic           = "Sum"
  period              = 300
  evaluation_periods  = 1
  comparison_operator = "GreaterThanThreshold"
  threshold           = 0
  treat_missing_data  = "notBreaching"
  alarm_actions       = [aws_sns_topic.alarms.arn]
}

resource "aws_cloudwatch_metric_alarm" "ses_bounces" {
  alarm_name        = "sangh-ses-bounces"
  alarm_description = "Over 2% of emails bounced. AWS reviews accounts at 5%. Runbook: ${local.runbooks}/ses-health.md"

  namespace           = "AWS/SES"
  metric_name         = "Reputation.BounceRate"
  statistic           = "Maximum"
  period              = 3600
  evaluation_periods  = 1
  comparison_operator = "GreaterThanThreshold"
  threshold           = 0.02
  treat_missing_data  = "ignore" # the rate is published only now and then
  alarm_actions       = [aws_sns_topic.alarms.arn]
}

resource "aws_cloudwatch_metric_alarm" "ses_complaints" {
  alarm_name        = "sangh-ses-complaints"
  alarm_description = "Over 0.05% of emails were marked as spam. AWS reviews accounts at 0.1%. Runbook: ${local.runbooks}/ses-health.md"

  namespace           = "AWS/SES"
  metric_name         = "Reputation.ComplaintRate"
  statistic           = "Maximum"
  period              = 3600
  evaluation_periods  = 1
  comparison_operator = "GreaterThanThreshold"
  threshold           = 0.0005
  treat_missing_data  = "ignore"
  alarm_actions       = [aws_sns_topic.alarms.arn]
}

locals {
  runbooks = "https://github.com/sangh-social/sangh-infra/blob/main/docs/runbooks"
}
