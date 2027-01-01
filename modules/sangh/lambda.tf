# One image, two functions. Terraform owns their settings; the backend's pipeline owns
# the image and which version is live (topic 18).

locals {
  settings = {
    APP_ENV    = var.env
    LOG_LEVEL  = var.log_level
    LOG_FORMAT = "json"

    # The Lambda Web Adapter in the image turns Lambda events into HTTP calls to this
    # port. HOST stays unset: the adapter needs no particular one.
    PORT                         = "8080"
    AWS_LWA_READINESS_CHECK_PATH = "/healthz"

    QUEUE_URL = aws_sqs_queue.jobs.url

    # The worker sends no email, but it refuses to start without these settings.
    MAIL_FROM = "${var.mail_from_name} <${local.mail_address}>"
    # Signs in with REVIEW_ACCOUNT_CODE from SSM. No email is ever sent to it.
    REVIEW_ACCOUNT_EMAIL = "review@${var.domain}"
  }
}

resource "aws_cloudwatch_log_group" "api" {
  name              = "/aws/lambda/${local.name}-api"
  retention_in_days = var.log_retention_days
}

resource "aws_cloudwatch_log_group" "worker" {
  name              = "/aws/lambda/${local.name}-worker"
  retention_in_days = var.log_retention_days
}

resource "aws_lambda_function" "api" {
  depends_on = [aws_cloudwatch_log_group.api, aws_iam_role_policy.api]

  function_name = "${local.name}-api"
  role          = aws_iam_role.api.arn
  package_type  = "Image"
  # Only for the first apply: `make placeholder-image` puts it there.
  image_uri     = "${data.aws_ecr_repository.sangh.repository_url}:placeholder"
  architectures = ["arm64"]
  memory_size   = 512
  timeout       = 10
  publish       = true # `live` below needs a numbered version

  reserved_concurrent_executions = var.api_reserved_concurrency

  image_config {
    command = ["api"]
  }

  environment {
    variables = local.settings
  }

  lifecycle {
    # Set by the pipeline and by `make restart`.
    ignore_changes = [image_uri, description]
  }
}

resource "aws_lambda_function" "worker" {
  depends_on = [aws_cloudwatch_log_group.worker, aws_iam_role_policy.worker]

  function_name = "${local.name}-worker"
  role          = aws_iam_role.worker.arn
  package_type  = "Image"
  image_uri     = "${data.aws_ecr_repository.sangh.repository_url}:placeholder"
  architectures = ["arm64"]
  memory_size   = 512
  timeout       = 60
  publish       = true

  image_config {
    command = ["worker"]
  }

  environment {
    variables = merge(local.settings, {
      # SQS batches are not HTTP; the adapter posts them here.
      AWS_LWA_PASS_THROUGH_PATH = "/internal/events"
      # Without this, a 500 counts as success and SQS deletes the whole batch.
      AWS_LWA_ERROR_STATUS_CODES = "500-599"
    })
  }

  lifecycle {
    ignore_changes = [image_uri, description]
  }
}

# Everything calls `live`, so a deploy or a rollback only moves this pointer. A change to
# the settings above therefore starts working only when `live` moves: run
# `make restart`, or deploy.
resource "aws_lambda_alias" "api" {
  name             = "live"
  function_name    = aws_lambda_function.api.function_name
  function_version = aws_lambda_function.api.version

  lifecycle {
    ignore_changes = [function_version]
  }
}

resource "aws_lambda_alias" "worker" {
  name             = "live"
  function_name    = aws_lambda_function.worker.function_name
  function_version = aws_lambda_function.worker.version

  lifecycle {
    ignore_changes = [function_version]
  }
}

# The API's own address. Anyone can call it, but without the secret that CloudFront adds
# the program answers only /healthz. The worker has no address at all.
resource "aws_lambda_function_url" "api" {
  function_name      = aws_lambda_function.api.function_name
  qualifier          = aws_lambda_alias.api.name
  authorization_type = "NONE"
}

# A public address needs both permissions since October 2025.
resource "aws_lambda_permission" "url" {
  statement_id           = "public-url"
  function_name          = aws_lambda_function.api.function_name
  qualifier              = aws_lambda_alias.api.name
  principal              = "*"
  action                 = "lambda:InvokeFunctionUrl"
  function_url_auth_type = "NONE"
}

resource "aws_lambda_permission" "url_invoke" {
  statement_id             = "public-url-invoke"
  function_name            = aws_lambda_function.api.function_name
  qualifier                = aws_lambda_alias.api.name
  principal                = "*"
  action                   = "lambda:InvokeFunction"
  invoked_via_function_url = true # only through the address, never directly
}
