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
    key          = "dev/terraform.tfstate"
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
      Environment = "dev"
      ManagedBy   = "terraform"
    }
  }
}

module "network" {
  source = "../../modules/network"

  name               = "steel-ledger-dev"
  availability_zones = ["us-east-1a", "us-east-1b"]
}

module "database" {
  source = "../../modules/database"

  name                    = "steel-ledger-dev"
  vpc_id                  = module.network.vpc_id
  subnet_ids              = module.network.private_subnet_ids
  allowed_security_groups = { api = module.network.api_security_group_id }

  # See docs/adr/0010-vpc-no-nat-and-rds.md
  backup_retention_days = 1
  deletion_protection   = false
  skip_final_snapshot   = true
  apply_immediately     = true
}
