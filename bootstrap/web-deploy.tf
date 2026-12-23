# Roles the web repo's CI uses to upload the site and clear the CDN cache.

locals {
  web_github_sub_repo = "joncripe@17099383/steel-ledger-web@1318911246"
}

data "aws_iam_policy_document" "web_deploy_trust" {
  for_each = toset(local.environments)

  statement {
    actions = ["sts:AssumeRoleWithWebIdentity"]

    principals {
      type        = "Federated"
      identifiers = [aws_iam_openid_connect_provider.github.arn]
    }

    condition {
      test     = "StringEquals"
      variable = "token.actions.githubusercontent.com:aud"
      values   = ["sts.amazonaws.com"]
    }

    condition {
      test     = "StringEquals"
      variable = "token.actions.githubusercontent.com:sub"
      values   = ["repo:${local.web_github_sub_repo}:environment:${each.key}"]
    }

    # stage and prod deploy only from main.
    dynamic "condition" {
      for_each = each.key == "dev" ? [] : [1]

      content {
        test     = "StringEquals"
        variable = "token.actions.githubusercontent.com:ref"
        values   = ["refs/heads/main"]
      }
    }
  }
}

resource "aws_iam_role" "web_deploy" {
  for_each = toset(local.environments)

  name               = "steel-ledger-${each.key}-web-deploy"
  description        = "GitHub Actions (joncripe/steel-ledger-web) via OIDC: publish the ${each.key} web site."
  assume_role_policy = data.aws_iam_policy_document.web_deploy_trust[each.key].json

  tags = {
    Project     = "steel-ledger"
    Environment = each.key
    Access      = "web-deploy"
    ManagedBy   = "terraform"
  }
}

data "aws_iam_policy_document" "web_deploy" {
  for_each = toset(local.environments)

  statement {
    sid       = "Upload"
    actions   = ["s3:PutObject"]
    resources = ["arn:aws:s3:::steel-ledger-${each.key}-web/*"]
  }

  # Only the env's own distribution, matched by tag.
  statement {
    sid       = "ClearCache"
    actions   = ["cloudfront:CreateInvalidation"]
    resources = ["arn:aws:cloudfront::${local.account_id}:distribution/*"]

    condition {
      test     = "StringEquals"
      variable = "aws:ResourceTag/Environment"
      values   = [each.key]
    }
  }
}

resource "aws_iam_role_policy" "web_deploy" {
  for_each = toset(local.environments)

  name   = "publish"
  role   = aws_iam_role.web_deploy[each.key].id
  policy = data.aws_iam_policy_document.web_deploy[each.key].json
}
