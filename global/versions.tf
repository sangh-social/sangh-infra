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
    key          = "global/terraform.tfstate"
    region       = "ap-southeast-1"
    encrypt      = true
    use_lockfile = true # two applies at once would damage the state
  }
}

provider "aws" {
  region = "ap-southeast-1"

  default_tags {
    tags = {
      app        = "sangh"
      env        = "shared"
      managed_by = "terraform"
    }
  }
}
