# stage environment for The Steel Ledger (web/API stack).
#
# Applied from Run workflow (ADR 0009).
#
# The EC2 Mac lives separately in environments/dev-mac.

terraform {
  required_version = ">= 1.10.0" # use_lockfile needs 1.10+

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 5.0"
    }
  }

  # Key must stay under "stage/": the stage CI roles can only touch that prefix.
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
