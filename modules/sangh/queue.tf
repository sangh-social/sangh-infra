resource "aws_sqs_queue" "jobs" {
  name = "${local.name}-jobs"
  # Six times the worker's 60 s, as AWS advises. The worker sets a shorter or longer
  # wait itself when a job fails.
  visibility_timeout_seconds = 360
  sqs_managed_sse_enabled    = true

  redrive_policy = jsonencode({
    deadLetterTargetArn = aws_sqs_queue.dead.arn
    maxReceiveCount     = 5 # the same as outbox.MaxTries in the backend
  })
}

# Jobs that failed every try wait here for a person. Any message raises an alarm.
resource "aws_sqs_queue" "dead" {
  name                      = "${local.name}-jobs-dead"
  message_retention_seconds = 14 * 24 * 60 * 60 # the longest SQS allows
  sqs_managed_sse_enabled   = true
}

resource "aws_sqs_queue_redrive_allow_policy" "dead" {
  queue_url = aws_sqs_queue.dead.url

  redrive_allow_policy = jsonencode({
    redrivePermission = "byQueue"
    sourceQueueArns   = [aws_sqs_queue.jobs.arn]
  })
}

resource "aws_lambda_event_source_mapping" "jobs" {
  depends_on = [aws_iam_role_policy.worker]

  event_source_arn        = aws_sqs_queue.jobs.arn
  function_name           = aws_lambda_alias.worker.arn
  batch_size              = 5                           # 5 jobs of 10 s fit in the worker's 50 s
  function_response_types = ["ReportBatchItemFailures"] # only failed jobs are retried

  scaling_config {
    maximum_concurrency = 5 # so a burst cannot use up Neon's connections
  }
}
