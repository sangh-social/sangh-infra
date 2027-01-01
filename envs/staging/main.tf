module "sangh" {
  source = "../../modules/sangh"

  providers = {
    aws           = aws
    aws.us_east_1 = aws.us_east_1
  }

  env                = "staging"
  domain             = var.domain
  api_subdomain      = "api.staging"
  mail_from_name     = "Sangh Staging"
  log_level          = "debug"
  log_retention_days = 7

  # Turn on with the first real deploy (B12b).
  schedules_enabled = false

  # The `staging` branch of monolith-backend. The ids are GitHub's and public; to see them:
  #   gh api repos/sangh-social/monolith-backend/actions/oidc/customization/sub
  deploy_subject = "repo:sangh-social@374981384/monolith-backend@1516047689:ref:refs/heads/staging"
}
