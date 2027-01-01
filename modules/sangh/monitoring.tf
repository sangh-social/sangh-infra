# Free limits for the whole account: 10 alarm metrics, 10 custom metrics, 3 dashboards.
# This environment uses 6 alarm metrics (the error rate reads two) and 2 custom metrics.

locals {
  runbooks          = "https://github.com/sangh-social/sangh-infra/blob/main/docs/runbooks"
  metrics_namespace = "Sangh/${var.env}"
}

# --- Counting log lines -------------------------------------------------------------
# The texts are the exact `msg` values in the backend. Changing one there silences its
# alarm, so change both together.

resource "aws_cloudwatch_log_metric_filter" "failed_jobs" {
  name           = "failed-jobs"
  log_group_name = aws_cloudwatch_log_group.worker.name

  pattern = "{ ${join(" || ", [
    "$.msg = \"job failed for good\"",
    "$.msg = \"job given up after 7 days\"",
    "$.msg = \"job not started in time on its last try\"",
    "$.msg = \"unreadable message dropped\"",
  ])} }"

  metric_transformation {
    namespace = local.metrics_namespace
    name      = "FailedJobs"
    value     = "1"
  }
}

# The API and the worker can both fail to queue an event, so both are counted, into one
# metric.
resource "aws_cloudwatch_log_metric_filter" "event_not_queued" {
  for_each = {
    api    = aws_cloudwatch_log_group.api.name
    worker = aws_cloudwatch_log_group.worker.name
  }

  name           = "event-not-queued"
  log_group_name = each.value
  pattern        = "{ $.msg = \"event not queued*\" }"

  metric_transformation {
    namespace = local.metrics_namespace
    name      = "StuckEvents"
    value     = "1"
  }
}

# The daily sweep logs how many events it found undelivered and sent again.
resource "aws_cloudwatch_log_metric_filter" "events_resent" {
  name           = "events-resent"
  log_group_name = aws_cloudwatch_log_group.worker.name
  pattern        = "{ $.msg = \"daily sweep*\" && $.events_resent > 0 }"

  metric_transformation {
    namespace = local.metrics_namespace
    name      = "StuckEvents"
    value     = "$.events_resent"
  }
}

# --- Alarms -------------------------------------------------------------------------
# Lambda throttles and SES health are counted per account, so they are in global/.

resource "aws_cloudwatch_metric_alarm" "api_errors" {
  alarm_name          = "${local.name}-api-errors"
  alarm_description   = "Over 1% of requests failed with a 5xx in 5 minutes. Runbook: ${local.runbooks}/api-errors.md"
  comparison_operator = "GreaterThanThreshold"
  threshold           = 1
  evaluation_periods  = 1
  treat_missing_data  = "notBreaching"
  alarm_actions       = [data.aws_sns_topic.alarms.arn]

  metric_query {
    id          = "rate"
    label       = "5xx, % of requests"
    expression  = "100 * errors / requests"
    return_data = true
  }

  # Lambda counts requests to the address by itself. The warm-up does not use the
  # address, so it does not hide errors.
  metric_query {
    id = "errors"
    metric {
      namespace   = "AWS/Lambda"
      metric_name = "Url5xxCount"
      dimensions  = { FunctionName = aws_lambda_function.api.function_name }
      period      = 300
      stat        = "Sum"
    }
  }

  metric_query {
    id = "requests"
    metric {
      namespace   = "AWS/Lambda"
      metric_name = "UrlRequestCount"
      dimensions  = { FunctionName = aws_lambda_function.api.function_name }
      period      = 300
      stat        = "Sum"
    }
  }
}

resource "aws_cloudwatch_metric_alarm" "api_latency" {
  alarm_name        = "${local.name}-api-latency"
  alarm_description = "The slowest 5% of requests took over 1 s for 15 minutes. Runbook: ${local.runbooks}/api-latency.md"
  namespace         = "AWS/Lambda"
  # AWS recommends Average or Maximum for this metric and does not promise percentiles.
  # Without them this alarm would stay quiet for ever, so the runbook has a check to do
  # after the first traffic, and what to use instead.
  metric_name         = "UrlRequestLatency"
  dimensions          = { FunctionName = aws_lambda_function.api.function_name }
  extended_statistic  = "p95"
  period              = 300
  evaluation_periods  = 3
  comparison_operator = "GreaterThanThreshold"
  threshold           = 1000 # milliseconds; the target is 300, but a cold start alone takes longer
  treat_missing_data  = "notBreaching"
  alarm_actions       = [data.aws_sns_topic.alarms.arn]
}

resource "aws_cloudwatch_metric_alarm" "dead_letter_queue" {
  alarm_name          = "${local.name}-dead-letter-queue"
  alarm_description   = "A job failed all 5 tries. Runbook: ${local.runbooks}/dead-letter-queue.md"
  namespace           = "AWS/SQS"
  metric_name         = "ApproximateNumberOfMessagesVisible"
  dimensions          = { QueueName = aws_sqs_queue.dead.name }
  statistic           = "Maximum"
  period              = 300
  evaluation_periods  = 1
  comparison_operator = "GreaterThanThreshold"
  threshold           = 0
  treat_missing_data  = "notBreaching" # an unused queue sends no numbers
  alarm_actions       = [data.aws_sns_topic.alarms.arn]
}

resource "aws_cloudwatch_metric_alarm" "failed_jobs" {
  alarm_name          = "${local.name}-failed-jobs"
  alarm_description   = "A job failed and will not be tried again. Runbook: ${local.runbooks}/failed-jobs.md"
  namespace           = local.metrics_namespace
  metric_name         = "FailedJobs"
  statistic           = "Sum"
  period              = 300
  evaluation_periods  = 1
  comparison_operator = "GreaterThanThreshold"
  threshold           = 0
  treat_missing_data  = "notBreaching"
  alarm_actions       = [data.aws_sns_topic.alarms.arn]
}

resource "aws_cloudwatch_metric_alarm" "stuck_events" {
  alarm_name          = "${local.name}-stuck-events"
  alarm_description   = "An event was not queued, or the daily sweep found one undelivered. Runbook: ${local.runbooks}/stuck-events.md"
  namespace           = local.metrics_namespace
  metric_name         = "StuckEvents"
  statistic           = "Sum"
  period              = 300
  evaluation_periods  = 1
  comparison_operator = "GreaterThanThreshold"
  threshold           = 0
  treat_missing_data  = "notBreaching"
  alarm_actions       = [data.aws_sns_topic.alarms.arn]
}

# --- Dashboard ----------------------------------------------------------------------

locals {
  api    = aws_lambda_function.api.function_name
  worker = aws_lambda_function.worker.function_name

  # Each row is [title, statistic, metrics], drawn two to a line.
  charts = [
    ["Requests", "Sum", [
      ["AWS/Lambda", "UrlRequestCount", "FunctionName", local.api, { label = "all" }],
      ["AWS/Lambda", "Url4xxCount", "FunctionName", local.api, { label = "4xx" }],
      ["AWS/Lambda", "Url5xxCount", "FunctionName", local.api, { label = "5xx" }],
    ]],
    ["Response time, ms (target: p95 under 300)", "p95", [
      ["AWS/Lambda", "UrlRequestLatency", "FunctionName", local.api, { label = "p95" }],
      ["AWS/Lambda", "UrlRequestLatency", "FunctionName", local.api, { label = "p50", stat = "p50" }],
    ]],
    ["Function errors and throttles", "Sum", [
      ["AWS/Lambda", "Errors", "FunctionName", local.api, { label = "API errors" }],
      ["AWS/Lambda", "Errors", "FunctionName", local.worker, { label = "worker errors" }],
      ["AWS/Lambda", "Throttles", "FunctionName", local.api, { label = "API throttles" }],
      ["AWS/Lambda", "Throttles", "FunctionName", local.worker, { label = "worker throttles" }],
    ]],
    ["Copies running at once", "Maximum", [
      ["AWS/Lambda", "ConcurrentExecutions", "FunctionName", local.api, { label = "API" }],
      ["AWS/Lambda", "ConcurrentExecutions", "FunctionName", local.worker, { label = "worker" }],
    ]],
    ["Jobs waiting", "Maximum", [
      ["AWS/SQS", "ApproximateNumberOfMessagesVisible", "QueueName", aws_sqs_queue.jobs.name, { label = "queue" }],
      ["AWS/SQS", "ApproximateNumberOfMessagesVisible", "QueueName", aws_sqs_queue.dead.name, { label = "dead-letter queue" }],
    ]],
    ["Age of the oldest job, s", "Maximum", [
      ["AWS/SQS", "ApproximateAgeOfOldestMessage", "QueueName", aws_sqs_queue.jobs.name, { label = "age" }],
    ]],
    ["Failed jobs and stuck events", "Sum", [
      [local.metrics_namespace, "FailedJobs", { label = "failed jobs" }],
      [local.metrics_namespace, "StuckEvents", { label = "stuck events" }],
    ]],
    ["Email bounces and complaints, share of emails (whole account)", "Maximum", [
      ["AWS/SES", "Reputation.BounceRate", { label = "bounces" }],
      ["AWS/SES", "Reputation.ComplaintRate", { label = "complaints" }],
    ]],
  ]
}

resource "aws_cloudwatch_dashboard" "main" {
  dashboard_name = local.name

  dashboard_body = jsonencode({
    widgets = [for i, chart in local.charts : {
      type   = "metric"
      x      = (i % 2) * 12
      y      = floor(i / 2) * 6
      width  = 12
      height = 6
      properties = {
        title   = chart[0]
        stat    = chart[1]
        metrics = chart[2]
        region  = local.region
        period  = 300
        view    = "timeSeries"
        yAxis   = { left = { min = 0 } }
      }
    }]
  })
}

# --- Saved searches, under Logs Insights in the console -------------------------------

locals {
  api_log  = aws_cloudwatch_log_group.api.name
  work_log = aws_cloudwatch_log_group.worker.name

  queries = {
    "errors-grouped" = {
      logs  = [local.api_log, local.work_log]
      query = <<-EOT
        filter level = "ERROR"
        | stats count(*) as times, latest(@timestamp) as last, latest(request_id) as example by msg, error_code, version
        | sort times desc
      EOT
    }
    "failed-requests" = {
      logs  = [local.api_log]
      query = <<-EOT
        filter msg = "request" and status >= 500
        | fields @timestamp, method, path, status, ms, request_id, version
        | sort @timestamp desc
        | limit 100
      EOT
    }
    "slow-operations" = {
      logs  = [local.api_log]
      query = <<-EOT
        filter msg = "request"
        | stats count(*) as requests, pct(ms, 50) as p50, pct(ms, 95) as p95, max(ms) as slowest by method, path
        | sort p95 desc
      EOT
    }
    "one-request" = {
      logs  = [local.api_log, local.work_log]
      query = <<-EOT
        filter request_id = "PASTE-THE-REQUEST-ID"
        | fields @timestamp, @log, level, msg, error_code, err, @message
        | sort @timestamp asc
      EOT
    }
    "job-problems" = {
      logs  = [local.work_log]
      query = <<-EOT
        filter level in ["WARN", "ERROR"]
        | fields @timestamp, level, msg, handler, task, event_id, err, request_id
        | sort @timestamp desc
        | limit 100
      EOT
    }
  }
}

resource "aws_cloudwatch_query_definition" "main" {
  for_each = local.queries

  name            = "${local.name}/${each.key}"
  log_group_names = each.value.logs
  query_string    = each.value.query
}
