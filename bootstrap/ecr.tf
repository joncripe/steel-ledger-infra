# See docs/adr/0006-shared-ecr-registry.md

resource "aws_ecr_repository" "api" {
  #checkov:skip=CKV_AWS_136:Default AES256 encryption is enough. Images hold no secrets, and pull/push is controlled by IAM; a KMS key would add cost and key-policy grants for every role that pulls.
  name = "steel-ledger-api"

  image_tag_mutability = "IMMUTABLE"

  image_scanning_configuration {
    scan_on_push = true
  }

  tags = {
    Project   = "steel-ledger"
    ManagedBy = "terraform"
  }
}

resource "aws_ecr_lifecycle_policy" "api" {
  repository = aws_ecr_repository.api.name

  policy = jsonencode({
    rules = [
      {
        rulePriority = 1
        description  = "Expire untagged images (failed or superseded builds) after 7 days"
        selection = {
          tagStatus   = "untagged"
          countType   = "sinceImagePushed"
          countUnit   = "days"
          countNumber = 7
        }
        action = { type = "expire" }
      },
      # See docs/adr/0006-shared-ecr-registry.md
    ]
  })
}
