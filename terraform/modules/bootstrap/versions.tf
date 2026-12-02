terraform {
  # S3 backend with use_lockfile (no DynamoDB) requires Terraform >= 1.10
  required_version = ">= 1.11.0"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "6.44"
    }

    hcp = {
      source  = "hashicorp/hcp"
      version = "0.115"
    }
  }
}
