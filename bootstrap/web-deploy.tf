# See docs/adr/0011-dns-and-static-web-hosting.md

resource "aws_iam_role" "web_deploy" {
  for_each = toset(local.environments)

  name               = "steel-ledger-${each.key}-web-deploy"
  description        = "GitHub Actions (joncripe/steel-ledger-web) via OIDC: publish the ${each.key} web site."
  assume_role_policy = data.aws_iam_policy_document.deploy_trust["web-${each.key}"].json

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
