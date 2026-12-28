# See docs/adr/0009-ci-apply-and-promotion.md

terraform {
  required_version = ">= 1.10.0"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 5.0"
    }
  }

  backend "s3" {
    bucket       = "steel-ledger-tfstate"
    key          = "stage/terraform.tfstate"
    region       = "us-east-1"
    use_lockfile = true
    encrypt      = true
  }
}

provider "aws" {
  region = var.aws_region

  default_tags {
    tags = {
      Project     = "steel-ledger"
      Environment = "stage"
      ManagedBy   = "terraform"
    }
  }
}
