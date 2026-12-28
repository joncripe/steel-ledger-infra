# See docs/adr/0008-ci-plan-apply-role-split.md

locals {
  github_repo = "joncripe/steel-ledger-infra"

  # See docs/adr/0005-github-oidc-for-ci.md
  github_sub_repo = "joncripe@17099383/steel-ledger-infra@1319805938"

  environments = ["dev", "stage", "prod"]

  # See docs/gotchas.md
  plan_subs = ["pull_request", "ref:refs/heads/main"]

  ci_roles = merge(
    {
      "bootstrap-plan" = {
        env          = "bootstrap"
        access       = "plan"
        state_prefix = "bootstrap"
        subs         = local.plan_subs
      }
    },
    { for env in local.environments : "${env}-plan" => {
      env          = env
      access       = "plan"
      state_prefix = env
      subs         = local.plan_subs
    } },
    { for env in local.environments : "${env}-apply" => {
      env          = env
      access       = "apply"
      state_prefix = env
      subs         = ["environment:${env}"]
    } },
  )
}

resource "aws_iam_openid_connect_provider" "github" {
  url            = "https://token.actions.githubusercontent.com"
  client_id_list = ["sts.amazonaws.com"]

  # See docs/gotchas.md

  tags = {
    Project   = "steel-ledger"
    ManagedBy = "terraform"
  }
}

data "aws_iam_policy_document" "ci_trust" {
  for_each = local.ci_roles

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
      values   = [for ctx in each.value.subs : "repo:${local.github_sub_repo}:${ctx}"]
    }

    dynamic "condition" {
      for_each = each.value.access == "apply" && each.value.env != "dev" ? [1] : []

      content {
        test     = "StringEquals"
        variable = "token.actions.githubusercontent.com:ref"
        values   = ["refs/heads/main"]
      }
    }
  }
}

resource "aws_iam_role" "ci" {
  for_each = local.ci_roles

  name               = "steel-ledger-${each.key}"
  description        = "GitHub Actions (${local.github_repo}) via OIDC: ${each.value.access} for ${each.value.env}."
  assume_role_policy = data.aws_iam_policy_document.ci_trust[each.key].json

  tags = {
    Project     = "steel-ledger"
    Environment = each.value.env
    Access      = each.value.access
    ManagedBy   = "terraform"
  }
}
