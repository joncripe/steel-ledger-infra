# See docs/adr/0014-api-hosting.md

resource "aws_iam_role" "api_deploy" {
  for_each = toset(local.environments)

  name               = "steel-ledger-${each.key}-api-deploy"
  description        = "GitHub Actions (joncripe/steel-ledger-api) via OIDC: push, migrate and deploy the ${each.key} API."
  assume_role_policy = data.aws_iam_policy_document.deploy_trust["api-${each.key}"].json

  tags = {
    Project     = "steel-ledger"
    Environment = each.key
    Access      = "api-deploy"
    ManagedBy   = "terraform"
  }
}

data "aws_iam_policy_document" "api_deploy" {
  for_each = toset(local.environments)

  statement {
    sid       = "RegistryLogin"
    actions   = ["ecr:GetAuthorizationToken"]
    resources = ["*"]
  }

  statement {
    sid = "PushImage"
    actions = [
      "ecr:BatchCheckLayerAvailability",
      "ecr:BatchGetImage",
      "ecr:CompleteLayerUpload",
      "ecr:DescribeImages",
      "ecr:GetDownloadUrlForLayer",
      "ecr:InitiateLayerUpload",
      "ecr:PutImage",
      "ecr:UploadLayerPart",
    ]
    resources = [aws_ecr_repository.api.arn]
  }

  statement {
    sid       = "ReadTaskDefinition"
    actions   = ["ecs:DescribeTaskDefinition"]
    resources = ["*"]
  }

  statement {
    sid       = "RegisterTaskDefinition"
    actions   = ["ecs:RegisterTaskDefinition"]
    resources = [local.api[each.key].task_definition_arn]
  }

  statement {
    sid       = "RunMigration"
    actions   = ["ecs:RunTask"]
    resources = [local.api[each.key].task_definition_arn]

    condition {
      test     = "ArnEquals"
      variable = "ecs:cluster"
      values   = [local.api[each.key].cluster_arn]
    }
  }

  statement {
    sid       = "WatchMigration"
    actions   = ["ecs:DescribeTasks"]
    resources = [local.api[each.key].task_arn]
  }

  statement {
    sid       = "UpdateService"
    actions   = ["ecs:DescribeServices", "ecs:UpdateService"]
    resources = [local.api[each.key].service_arn]
  }

  statement {
    sid       = "PassApiRoles"
    actions   = ["iam:PassRole"]
    resources = local.api[each.key].role_arns

    condition {
      test     = "StringEquals"
      variable = "iam:PassedToService"
      values   = ["ecs-tasks.amazonaws.com"]
    }
  }
}

resource "aws_iam_role_policy" "api_deploy" {
  for_each = toset(local.environments)

  name   = "deploy"
  role   = aws_iam_role.api_deploy[each.key].id
  policy = data.aws_iam_policy_document.api_deploy[each.key].json
}
