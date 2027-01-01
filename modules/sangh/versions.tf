terraform {
  required_version = "~> 1.17.3"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 6.75"
      # CloudFront reads its certificate only from us-east-1.
      configuration_aliases = [aws.us_east_1]
    }
  }
}
