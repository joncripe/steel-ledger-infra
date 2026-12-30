# See docs/adr/0005-github-oidc-for-ci.md

locals {
  deploy_repos = {
    web = "joncripe@17099383/steel-ledger-web@1318911246"
    api = "joncripe@17099383/steel-ledger-api@1318907887"
  }

  deploy_trusts = merge([
    for app, repo in local.deploy_repos : {
      for env in local.environments : "${app}-${env}" => { repo = repo, env = env }
    }
  ]...)
}

data "aws_iam_policy_document" "deploy_trust" {
  for_each = local.deploy_trusts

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
      values   = ["repo:${each.value.repo}:environment:${each.value.env}"]
    }

    dynamic "condition" {
      for_each = each.value.env == "dev" ? [] : [1]

      content {
        test     = "StringEquals"
        variable = "token.actions.githubusercontent.com:ref"
        values   = ["refs/heads/main"]
      }
    }
  }
}
