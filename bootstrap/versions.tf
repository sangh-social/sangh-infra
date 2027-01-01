terraform {
  required_version = "~> 1.17.3"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 6.75"
    }
  }

  # No backend: this folder creates the bucket that holds everyone else's state, so
  # its own state starts as a local file. `make bootstrap` keeps a copy in the bucket.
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
