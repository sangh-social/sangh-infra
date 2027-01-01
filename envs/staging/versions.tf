terraform {
  required_version = "~> 1.17.3"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 6.75"
    }
  }

  # The bucket's name holds the account id, so it comes from backend.hcl.
  backend "s3" {
    key          = "staging/terraform.tfstate"
    region       = "ap-southeast-1"
    encrypt      = true
    use_lockfile = true # two applies at once would damage the state
  }
}

locals {
  tags = {
    app        = "sangh"
    env        = "staging"
    managed_by = "terraform"
  }
}

provider "aws" {
  region = "ap-southeast-1"

  default_tags {
    tags = local.tags
  }
}

# Only for the CloudFront certificate.
provider "aws" {
  alias  = "us_east_1"
  region = "us-east-1"

  default_tags {
    tags = local.tags
  }
}
