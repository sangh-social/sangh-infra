# Runs with `make test` against a pretend AWS. It checks the settings that the backend
# relies on and that fail silently when wrong.

mock_provider "aws" {
  mock_data "aws_caller_identity" {
    defaults = { account_id = "123456789012" }
  }
  mock_data "aws_region" {
    defaults = { region = "ap-southeast-1" }
  }
  mock_data "aws_ecr_repository" {
    defaults = {
      arn            = "arn:aws:ecr:ap-southeast-1:123456789012:repository/sangh"
      repository_url = "123456789012.dkr.ecr.ap-southeast-1.amazonaws.com/sangh"
    }
  }
  mock_data "aws_sns_topic" {
    defaults = { arn = "arn:aws:sns:ap-southeast-1:123456789012:sangh-alarms" }
  }
  mock_data "aws_iam_openid_connect_provider" {
    defaults = { arn = "arn:aws:iam::123456789012:oidc-provider/token.actions.githubusercontent.com" }
  }
  mock_resource "aws_iam_role" {
    defaults = { arn = "arn:aws:iam::123456789012:role/pretend" }
  }
  mock_resource "aws_cloudwatch_log_group" {
    defaults = { arn = "arn:aws:logs:ap-southeast-1:123456789012:log-group:pretend" }
  }
  mock_resource "aws_sqs_queue" {
    defaults = {
      arn = "arn:aws:sqs:ap-southeast-1:123456789012:pretend"
      url = "https://sqs.ap-southeast-1.amazonaws.com/123456789012/pretend"
    }
  }
  mock_resource "aws_lambda_function" {
    defaults = {
      arn     = "arn:aws:lambda:ap-southeast-1:123456789012:function:pretend"
      version = "1"
    }
  }
  mock_resource "aws_lambda_alias" {
    defaults = { arn = "arn:aws:lambda:ap-southeast-1:123456789012:function:pretend:live" }
  }
  mock_resource "aws_lambda_function_url" {
    defaults = { function_url = "https://pretend.lambda-url.ap-southeast-1.on.aws/" }
  }
  mock_resource "aws_scheduler_schedule_group" {
    defaults = { arn = "arn:aws:scheduler:ap-southeast-1:123456789012:schedule-group/pretend" }
  }
  mock_resource "aws_cloudfront_key_value_store" {
    defaults = { arn = "arn:aws:cloudfront::123456789012:key-value-store/pretend" }
  }
  mock_resource "aws_cloudfront_function" {
    defaults = { arn = "arn:aws:cloudfront::123456789012:function/pretend" }
  }
}

mock_provider "aws" {
  alias = "us_east_1"

  mock_resource "aws_acm_certificate" {
    defaults = {
      arn = "arn:aws:acm:us-east-1:123456789012:certificate/pretend"
      domain_validation_options = [{
        domain_name           = "api.staging.sangh.example.com"
        resource_record_name  = "_a.api.staging.sangh.example.com."
        resource_record_type  = "CNAME"
        resource_record_value = "_b.acm-validations.aws."
      }]
    }
  }
  mock_resource "aws_acm_certificate_validation" {
    defaults = { certificate_arn = "arn:aws:acm:us-east-1:123456789012:certificate/pretend" }
  }
}

variables {
  domain = "sangh.example.com"
}

# Inside a module, tests can only read outputs, so this runs the module itself.
run "settings" {
  module {
    source = "../../modules/sangh"
  }

  providers = {
    aws           = aws
    aws.us_east_1 = aws.us_east_1
  }

  variables {
    env                = "staging"
    api_subdomain      = "api.staging"
    mail_from_name     = "Sangh Staging"
    log_level          = "debug"
    log_retention_days = 7
    schedules_enabled  = false
    google_client_ids  = ["1-a.apps.googleusercontent.com", "1-b.apps.googleusercontent.com"]

    api_reserved_concurrency = 10
    deploy_subject           = "repo:example@1/backend@2:ref:refs/heads/staging"
  }

  # --- Functions ---
  assert {
    condition     = aws_lambda_function.api.timeout == 10 && aws_lambda_function.worker.timeout == 60
    error_message = "The backend's own time limits (8 s and 50 s) assume 10 s and 60 s."
  }
  assert {
    condition = alltrue([for f in [aws_lambda_function.api, aws_lambda_function.worker] :
      f.architectures[0] == "arm64" && f.memory_size == 512 && !contains(keys(f.environment[0].variables), "HOST")
    ])
    error_message = "Both functions are arm64 with 512 MB, and HOST is unset."
  }
  assert {
    condition = alltrue([for f in [aws_lambda_function.api, aws_lambda_function.worker] : alltrue([
      for name in ["APP_ENV", "QUEUE_URL", "MAIL_FROM", "REVIEW_ACCOUNT_EMAIL"] : f.environment[0].variables[name] != ""
    ])])
    error_message = "Both functions check the same settings at start."
  }
  assert {
    condition = alltrue([for f in [aws_lambda_function.api, aws_lambda_function.worker] : length(setintersection(
      keys(f.environment[0].variables),
      ["ORIGIN_SECRET", "INTERNAL_SECRET", "JWT_KEY", "DATABASE_URL", "MIGRATOR_DATABASE_URL", "REVIEW_ACCOUNT_CODE"],
    )) == 0])
    error_message = "Secrets come from SSM, never from Terraform."
  }
  assert {
    condition     = aws_lambda_function.api.reserved_concurrent_executions == 10
    error_message = "The cap on the public API is the cap on its cost."
  }
  assert {
    condition     = alltrue([for f in [aws_lambda_function.api, aws_lambda_function.worker] : f.environment[0].variables["GOOGLE_CLIENT_IDS"] == "1-a.apps.googleusercontent.com,1-b.apps.googleusercontent.com"])
    error_message = "The backend reads the ids as one list with commas."
  }
  assert {
    condition = (
      aws_lambda_function.worker.environment[0].variables["AWS_LWA_PASS_THROUGH_PATH"] == "/internal/events"
      && aws_lambda_function.worker.environment[0].variables["AWS_LWA_READINESS_CHECK_PATH"] == "/healthz"
      && aws_lambda_function.worker.environment[0].variables["AWS_LWA_ERROR_STATUS_CODES"] == "500-599"
    )
    error_message = "Without these, a failed batch counts as done and its jobs are lost."
  }

  # --- Queue ---
  assert {
    condition     = aws_sqs_queue.jobs.visibility_timeout_seconds == 360 && jsondecode(aws_sqs_queue.jobs.redrive_policy).maxReceiveCount == 5
    error_message = "The queue needs 6 minutes and 5 tries."
  }
  assert {
    condition = (
      aws_lambda_event_source_mapping.jobs.batch_size == 5
      && contains(aws_lambda_event_source_mapping.jobs.function_response_types, "ReportBatchItemFailures")
      && aws_lambda_event_source_mapping.jobs.scaling_config[0].maximum_concurrency == 5
    )
    error_message = "The trigger sends 5 jobs at most, to 5 workers at most, and accepts partial failures."
  }

  # --- Permissions ---
  assert {
    condition     = strcontains(aws_iam_role_policy.api.policy, "ses:SendEmail") && !strcontains(aws_iam_role_policy.worker.policy, "ses:")
    error_message = "Only the API sends email."
  }
  assert {
    condition     = strcontains(aws_iam_role_policy.api.policy, "sqs:SendMessage") && strcontains(aws_iam_role_policy.worker.policy, "sqs:SendMessage") && strcontains(aws_iam_role_policy.worker.policy, "sqs:ChangeMessageVisibility")
    error_message = "Both functions queue jobs; the worker also sets retry delays."
  }
  assert {
    condition     = !strcontains(aws_iam_role_policy.api.policy, "sangh-deploy") && !strcontains(aws_iam_role_policy.worker.policy, "sangh-deploy")
    error_message = "The functions must not read the login that can change the schema."
  }
  assert {
    condition     = jsondecode(aws_iam_role.deploy.assume_role_policy).Statement[0].Condition.StringEquals["token.actions.githubusercontent.com:sub"] == var.deploy_subject
    error_message = "Only one branch of the backend may deploy."
  }

  # --- Entrance ---
  assert {
    condition = length(setsubtract(
      ["Authorization", "CloudFront-Viewer-Address", "X-App-Version", "X-Platform", "X-Origin-Secret"],
      one(one(aws_cloudfront_origin_request_policy.api.headers_config).headers).items,
    )) == 0
    error_message = "The API needs all of these headers."
  }
  assert {
    condition     = !contains(one(one(aws_cloudfront_origin_request_policy.api.headers_config).headers).items, "Host")
    error_message = "Lambda refuses requests that carry CloudFront's host name."
  }
  assert {
    condition     = alltrue([for e in aws_cloudfront_distribution.api.custom_error_response : e.error_caching_min_ttl == 0])
    error_message = "One person's error must not be shown to another."
  }

  # --- Schedules ---
  assert {
    condition = (
      jsondecode(aws_scheduler_schedule.sweep.target[0].input).task == "sweep.daily"
      && aws_scheduler_schedule.sweep.schedule_expression_timezone == "Asia/Kolkata"
      && jsondecode(aws_scheduler_schedule.warm_up.target[0].input).rawPath == "/healthz"
    )
    error_message = "The sweep runs at 03:00 in India; the warm-up calls /healthz."
  }
}

# The environment as it is really called.
run "staging" {
  assert {
    condition     = output.api_url == "https://api.staging.sangh.example.com"
    error_message = "Wrong API address."
  }
}
