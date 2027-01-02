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

  # Anyone can call the API's address, so something must limit what a flood can cost. Our
  # account may run only 10 functions at once, which is that limit: about $8 a day. AWS
  # refuses a limit of our own (-1 means none) while the account's is below 110.
  # When AWS raises the account's, set 10 here at once, or nothing limits the cost.
  api_reserved_concurrency = -1

  # Turn on with the first real deploy (B12b).
  schedules_enabled = false

  # The `staging` branch of monolith-backend. Its deploy job must not set `environment:`:
  # GitHub would then send another subject, and AWS would refuse the sign-in.
  # The ids are GitHub's and public; to see them:
  #   gh api repos/sangh-social/monolith-backend/actions/oidc/customization/sub
  deploy_subject = "repo:sangh-social@374981384/monolith-backend@1516047689:ref:refs/heads/staging"
}
