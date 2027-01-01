resource "aws_scheduler_schedule_group" "main" {
  name = local.name
}

resource "aws_iam_role" "scheduler" {
  name = "${local.name}-scheduler"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Principal = { Service = "scheduler.amazonaws.com" }
      Action    = "sts:AssumeRole"
      Condition = {
        StringEquals = {
          "aws:SourceAccount" = local.account
          "aws:SourceArn"     = aws_scheduler_schedule_group.main.arn
        }
      }
    }]
  })
}

resource "aws_iam_role_policy" "scheduler" {
  name = "scheduler"
  role = aws_iam_role.scheduler.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Sid      = "WarmUp"
        Effect   = "Allow"
        Action   = "lambda:InvokeFunction"
        Resource = aws_lambda_alias.api.arn
      },
      {
        Sid      = "QueueSweep"
        Effect   = "Allow"
        Action   = "sqs:SendMessage"
        Resource = aws_sqs_queue.jobs.arn
      },
    ]
  })
}

# Keeps one copy of the API started, so most people do not wait for a cold start. It
# never touches the database, which must be able to sleep.
resource "aws_scheduler_schedule" "warm_up" {
  depends_on = [aws_iam_role_policy.scheduler]

  name                = "warm-up"
  group_name          = aws_scheduler_schedule_group.main.name
  description         = "GET /healthz on the API"
  schedule_expression = "rate(5 minutes)"
  state               = var.schedules_enabled ? "ENABLED" : "DISABLED"

  flexible_time_window {
    mode = "OFF"
  }

  target {
    arn      = aws_lambda_alias.api.arn
    role_arn = aws_iam_role.scheduler.arn

    # Scheduler calls the function directly, so this copies what its address would send.
    # Any other shape would be posted to /events instead.
    input = jsonencode({
      version        = "2.0"
      routeKey       = "$default"
      rawPath        = "/healthz"
      rawQueryString = ""
      headers        = {}
      requestContext = {
        http = { method = "GET", path = "/healthz" }
      }
      isBase64Encoded = false
    })

    retry_policy {
      maximum_retry_attempts = 0 # the next one is 5 minutes away
    }
  }
}

resource "aws_scheduler_schedule" "sweep" {
  depends_on = [aws_iam_role_policy.scheduler]

  name                         = "sweep-daily"
  group_name                   = aws_scheduler_schedule_group.main.name
  description                  = "Daily clean-up, and resending of lost jobs"
  schedule_expression          = "cron(0 3 * * ? *)"
  schedule_expression_timezone = "Asia/Kolkata"
  state                        = var.schedules_enabled ? "ENABLED" : "DISABLED"

  flexible_time_window {
    mode = "OFF"
  }

  target {
    arn      = aws_sqs_queue.jobs.arn
    role_arn = aws_iam_role.scheduler.arn
    input    = jsonencode({ task = "sweep.daily" })
  }
}
