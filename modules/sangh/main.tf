# One environment of Sangh. Each file holds one part:
#   lambda.tf       the two functions and their logs
#   iam.tf          what each function may do
#   queue.tf        the job queue and its dead-letter queue
#   schedule.tf     the warm-up and the daily sweep
#   cloudfront.tf   the public entrance
#   dns.tf          the address and its certificate
#   deploy_role.tf  what the backend's deploy pipeline may do
#   monitoring.tf   alarms, dashboard and saved log searches

data "aws_caller_identity" "current" {}

data "aws_region" "current" {}

# Created once for every environment, in global/ and bootstrap/. Found by name, so that
# no environment reads another state file.
data "aws_route53_zone" "main" {
  name = var.domain
}

data "aws_ecr_repository" "sangh" {
  name = "sangh"
}

data "aws_sns_topic" "alarms" {
  name = "sangh-alarms"
}

data "aws_iam_openid_connect_provider" "github" {
  url = "https://token.actions.githubusercontent.com"
}

locals {
  name     = "sangh-${var.env}"
  account  = data.aws_caller_identity.current.account_id
  region   = data.aws_region.current.region
  api_host = "${var.api_subdomain}.${var.domain}"

  # The app reads everything under this path at start.
  secrets_arn = "arn:aws:ssm:${local.region}:${local.account}:parameter/sangh/${var.env}"
  # The migrator's login can change the schema, so it is outside that path.
  deploy_secrets_arn = "arn:aws:ssm:${local.region}:${local.account}:parameter/sangh-deploy/${var.env}"

  mail_address = "login@${var.domain}"
}
