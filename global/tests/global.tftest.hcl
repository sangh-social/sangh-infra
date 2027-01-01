# Runs with `make test` against a pretend AWS.

mock_provider "aws" {
  mock_resource "aws_sns_topic" {
    defaults = { arn = "arn:aws:sns:ap-southeast-1:123456789012:sangh-alarms" }
  }
  mock_resource "aws_sesv2_email_identity" {
    defaults = {
      dkim_signing_attributes = {
        tokens = ["a", "b", "c"]
      }
    }
  }
}

variables {
  domain      = "sangh.example.com"
  alert_email = "you@example.com"
}

run "global" {
  assert {
    condition     = aws_ecr_repository.sangh.image_tag_mutability == "IMMUTABLE"
    error_message = "The image that passed on staging must be the one that ships."
  }
  assert {
    condition = toset([for n in aws_budgets_budget.monthly.notification : "${n.notification_type} ${n.threshold}"]) == toset([
      "ACTUAL 80", "ACTUAL 100", "FORECASTED 100",
    ])
    error_message = "The budget warns at 80% and 100%, and when 100% is expected."
  }
}

run "refuses_a_web_address" {
  command = plan
  variables {
    domain = "https://sangh.example.com"
  }
  expect_failures = [var.domain]
}
