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

  # Anyone can call the API's address, so this limits what a flood can cost: about $8 a
  # day at 10. AWS keeps 100 for other functions, so 10 needs an account quota of at least
  # 110. Check yours (docs/runbooks/setup/1-aws-account.md); with less, use -1, and the low
  # quota is the cap.
  api_reserved_concurrency = 10

  # Turn on with the first real deploy (B12b).
  schedules_enabled = false

  # The `staging` branch of monolith-backend. Its deploy job must not set `environment:`:
  # GitHub would then send another subject, and AWS would refuse the sign-in.
  # The ids are GitHub's and public; to see them:
  #   gh api repos/sangh-social/monolith-backend/actions/oidc/customization/sub
  deploy_subject = "repo:sangh-social@374981384/monolith-backend@1516047689:ref:refs/heads/staging"
}
