# See docs/adr/0008-ci-plan-apply-role-split.md

data "aws_caller_identity" "current" {}

locals {
  state_bucket_arn = aws_s3_bucket.tf_state.arn
  account_id       = data.aws_caller_identity.current.account_id

  apply_roles = { for k, r in local.ci_roles : k => r if r.access == "apply" }

  infra_envs        = ["dev"]
  infra_apply_roles = { for k, r in local.apply_roles : k => r if contains(local.infra_envs, r.env) }

  # Web DNS names
  web_dns = merge(
    { for env in local.env_subzones : env => {
      zone_arn     = aws_route53_zone.env[env].arn
      cert_names   = ["${env}.${local.domain}", "*.${env}.${local.domain}"]
      record_names = ["${env}.${local.domain}", "*.${env}.${local.domain}"]
    } },
    { prod = {
      zone_arn   = aws_route53_zone.apex.arn
      cert_names = [local.domain, "www.${local.domain}"]
      record_names = flatten([for name in [local.domain, "www.${local.domain}"] : [
        name,
        "_${join("", [for i in range(32) : "?"])}.${name}",
      ]])
    } },
  )

  # See docs/adr/0011-dns-and-static-web-hosting.md
  web_untaggable_arns = {
    for env in local.environments : env => env == "dev" ? [
      "arn:aws:cloudfront::${local.account_id}:origin-access-control/ENJOWHJUB8NPA",
      "arn:aws:cloudfront::${local.account_id}:response-headers-policy/36c9bbc2-4bd4-4cdd-8d73-77623b159903",
      ] : [
      "arn:aws:cloudfront::${local.account_id}:origin-access-control/*",
      "arn:aws:cloudfront::${local.account_id}:response-headers-policy/*",
    ]
  }

  # See docs/adr/0010-vpc-no-nat-and-rds.md
  network_write_actions = [
    "ec2:CreateVpc",
    "ec2:DeleteVpc",
    "ec2:ModifyVpcAttribute",
    "ec2:CreateSubnet",
    "ec2:DeleteSubnet",
    "ec2:ModifySubnetAttribute",
    "ec2:CreateInternetGateway",
    "ec2:DeleteInternetGateway",
    "ec2:AttachInternetGateway",
    "ec2:DetachInternetGateway",
    "ec2:CreateRouteTable",
    "ec2:DeleteRouteTable",
    "ec2:CreateRoute",
    "ec2:DeleteRoute",
    "ec2:ReplaceRoute",
    "ec2:AssociateRouteTable",
    "ec2:DisassociateRouteTable",
    "ec2:ReplaceRouteTableAssociation",
    "ec2:CreateVpcEndpoint",
    "ec2:ModifyVpcEndpoint",
    "ec2:DeleteVpcEndpoints",
    "ec2:CreateSecurityGroup",
    "ec2:DeleteSecurityGroup",
    "ec2:AuthorizeSecurityGroupIngress",
    "ec2:AuthorizeSecurityGroupEgress",
    "ec2:RevokeSecurityGroupIngress",
    "ec2:RevokeSecurityGroupEgress",
    "ec2:ModifySecurityGroupRules",
    "ec2:UpdateSecurityGroupRuleDescriptionsIngress",
    "ec2:UpdateSecurityGroupRuleDescriptionsEgress",
    "ec2:CreateTags",
    "ec2:DeleteTags",
  ]

  # Database writes
  database_write_actions = [
    "rds:CreateDBInstance",
    "rds:ModifyDBInstance",
    "rds:DeleteDBInstance",
    "rds:RebootDBInstance",
    # See docs/gotchas.md
    "rds:CreateDBSubnetGroup",
    "rds:ModifyDBSubnetGroup",
    "rds:DeleteDBSubnetGroup",
    "rds:CreateDBParameterGroup",
    "rds:ModifyDBParameterGroup",
    "rds:ResetDBParameterGroup",
    "rds:DeleteDBParameterGroup",
    "rds:AddTagsToResource",
    "rds:RemoveTagsFromResource",
  ]

  # Web bucket writes
  web_bucket_write_actions = [
    "s3:CreateBucket",
    "s3:DeleteBucket",
    "s3:PutBucketTagging",
    "s3:PutBucketPolicy",
    "s3:DeleteBucketPolicy",
    "s3:PutBucketPublicAccessBlock",
    "s3:PutBucketOwnershipControls",
    "s3:PutBucketVersioning",
    "s3:PutEncryptionConfiguration",
    "s3:PutLifecycleConfiguration",
  ]

  # See docs/adr/0011-dns-and-static-web-hosting.md
  web_cdn_create_actions = [
    "cloudfront:CreateDistribution",
    "cloudfront:CreateOriginAccessControl",
    "cloudfront:CreateResponseHeadersPolicy",
  ]

  web_cdn_manage_actions = [
    "cloudfront:UpdateDistribution",
    "cloudfront:DeleteDistribution",
    "cloudfront:TagResource",
    "cloudfront:UntagResource",
  ]

  web_untaggable_actions = [
    "cloudfront:UpdateOriginAccessControl",
    "cloudfront:DeleteOriginAccessControl",
    "cloudfront:UpdateResponseHeadersPolicy",
    "cloudfront:DeleteResponseHeadersPolicy",
  ]

  web_cdn_write_actions = concat(
    local.web_cdn_create_actions,
    local.web_cdn_manage_actions,
    local.web_untaggable_actions,
  )

  # Certificate writes
  cert_write_actions = [
    "acm:DeleteCertificate",
    "acm:AddTagsToCertificate",
    "acm:RemoveTagsFromCertificate",
  ]

  # Tag-guarded writes
  tag_guarded_actions = concat(
    local.network_write_actions,
    local.database_write_actions,
    local.web_bucket_write_actions,
    local.web_cdn_write_actions,
    ["acm:RequestCertificate"],
    local.cert_write_actions,
    local.gateway_write_actions,
    local.discovery_write_actions,
  )
}

# Read access
resource "aws_iam_role_policy_attachment" "ci_read" {
  for_each = local.ci_roles

  role       = aws_iam_role.ci[each.key].name
  policy_arn = "arn:aws:iam::aws:policy/ReadOnlyAccess"
}

# Guardrails
data "aws_iam_policy_document" "ci_guardrails" {
  for_each = local.ci_roles

  # State
  statement {
    sid           = "OnlyOwnStateObjects"
    effect        = "Deny"
    actions       = ["s3:GetObject", "s3:GetObjectVersion"]
    not_resources = ["${local.state_bucket_arn}/${each.value.state_prefix}/*"]
  }

  # Secrets
  statement {
    sid       = "NoSecretValues"
    effect    = "Deny"
    actions   = ["secretsmanager:GetSecretValue", "secretsmanager:BatchGetSecretValue"]
    resources = ["*"]
  }

  # Logs
  statement {
    sid    = "NoLogContents"
    effect = "Deny"
    actions = [
      "logs:GetLogEvents",
      "logs:FilterLogEvents",
      "logs:StartQuery",
      "logs:GetQueryResults",
      "logs:StartLiveTail",
      "logs:GetLogRecord",
      "logs:Unmask",
    ]
    resources = ["*"]
  }

  # DNS zones
  statement {
    sid    = "NoZoneChanges"
    effect = "Deny"
    actions = [
      "route53:UpdateHostedZoneComment",
      "route53:ChangeTagsForResource",
      "route53:AssociateVPCWithHostedZone",
      "route53:DisassociateVPCFromHostedZone",
      "route53:CreateVPCAssociationAuthorization",
      "route53:DeleteVPCAssociationAuthorization",
      "route53:CreateKeySigningKey",
      "route53:ActivateKeySigningKey",
      "route53:DeactivateKeySigningKey",
      "route53:DeleteKeySigningKey",
      "route53:EnableHostedZoneDNSSEC",
      "route53:DisableHostedZoneDNSSEC",
      "route53:CreateQueryLoggingConfig",
      "route53:DeleteQueryLoggingConfig",
      "route53:CreateReusableDelegationSet",
      "route53:DeleteReusableDelegationSet",
    ]
    resources = ["*"]
  }

  # See docs/adr/0014-api-hosting.md
  statement {
    sid       = "NoZoneCreateOrDelete"
    effect    = "Deny"
    actions   = ["route53:CreateHostedZone", "route53:DeleteHostedZone"]
    resources = ["*"]

    dynamic "condition" {
      for_each = contains(keys(local.infra_apply_roles), each.key) ? [1] : []

      content {
        test     = "Bool"
        variable = "aws:ViaAWSService"
        values   = ["false"]
      }
    }
  }

  # Zone wiring records
  statement {
    sid       = "NoZoneWiringRecords"
    effect    = "Deny"
    actions   = ["route53:ChangeResourceRecordSets"]
    resources = ["*"]

    condition {
      test     = "ForAnyValue:StringEquals"
      variable = "route53:ChangeResourceRecordSetsRecordTypes"
      values   = ["NS", "SOA"]
    }
  }

  # Domain registration
  statement {
    sid    = "NoDomainChanges"
    effect = "Deny"
    actions = [
      "route53domains:Accept*",
      "route53domains:Associate*",
      "route53domains:Cancel*",
      "route53domains:Change*",
      "route53domains:Delete*",
      "route53domains:Disable*",
      "route53domains:Disassociate*",
      "route53domains:Enable*",
      "route53domains:Push*",
      "route53domains:Register*",
      "route53domains:Reject*",
      "route53domains:Renew*",
      "route53domains:Resend*",
      "route53domains:Retrieve*",
      "route53domains:Transfer*",
      "route53domains:Update*",
    ]
    resources = ["*"]
  }
}

resource "aws_iam_role_policy" "ci_guardrails" {
  for_each = local.ci_roles

  name   = "guardrails"
  role   = aws_iam_role.ci[each.key].id
  policy = data.aws_iam_policy_document.ci_guardrails[each.key].json
}

# State writes
data "aws_iam_policy_document" "ci_state_write" {
  for_each = local.apply_roles

  statement {
    sid       = "WriteOwnState"
    actions   = ["s3:PutObject"]
    resources = ["${local.state_bucket_arn}/${each.value.state_prefix}/*"]
  }

  statement {
    sid       = "ReleaseOwnLock"
    actions   = ["s3:DeleteObject"]
    resources = ["${local.state_bucket_arn}/${each.value.state_prefix}/*.tflock"]
  }
}

resource "aws_iam_role_policy" "ci_state_write" {
  for_each = local.apply_roles

  name   = "state-write"
  role   = aws_iam_role.ci[each.key].id
  policy = data.aws_iam_policy_document.ci_state_write[each.key].json
}

# VPC and database writes
data "aws_iam_policy_document" "ci_infra_write" {
  #checkov:skip=CKV_AWS_356:EC2/RDS resource IDs don't exist until create, so these allows use "*". They're limited to one region, and the Deny statements below block other environments' resources.
  #checkov:skip=CKV_AWS_111:Same as above. Write access is constrained by region and the environment-tag Deny statements, not by ARN.
  for_each = local.infra_apply_roles

  statement {
    sid       = "Network"
    actions   = local.network_write_actions
    resources = ["*"]

    condition {
      test     = "StringEquals"
      variable = "aws:RequestedRegion"
      values   = [var.aws_region]
    }
  }

  statement {
    sid       = "Database"
    actions   = local.database_write_actions
    resources = ["*"]

    condition {
      test     = "StringEquals"
      variable = "aws:RequestedRegion"
      values   = [var.aws_region]
    }
  }

  # Database logs
  statement {
    sid = "DatabaseLogGroups"
    actions = [
      "logs:CreateLogGroup",
      "logs:DeleteLogGroup",
      "logs:PutRetentionPolicy",
      "logs:DeleteRetentionPolicy",
      "logs:TagResource",
      "logs:UntagResource",
    ]
    resources = ["arn:aws:logs:${var.aws_region}:${local.account_id}:log-group:/aws/rds/instance/steel-ledger-${each.value.env}/*"]
  }

  # Database password
  statement {
    sid = "RdsManagedPassword"
    actions = [
      "secretsmanager:CreateSecret",
      "secretsmanager:TagResource",
      "secretsmanager:RotateSecret",
      "secretsmanager:DeleteSecret",
    ]
    resources = ["arn:aws:secretsmanager:${var.aws_region}:${local.account_id}:secret:rds!*"]
  }

  # See docs/gotchas.md
  statement {
    sid       = "RdsServiceLinkedRole"
    actions   = ["iam:CreateServiceLinkedRole"]
    resources = ["arn:aws:iam::${local.account_id}:role/aws-service-role/rds.amazonaws.com/AWSServiceRoleForRDS"]

    condition {
      test     = "StringEquals"
      variable = "iam:AWSServiceName"
      values   = ["rds.amazonaws.com"]
    }
  }
}

# Web site writes
data "aws_iam_policy_document" "ci_web_write" {
  #checkov:skip=CKV_AWS_356:CloudFront Create* and acm:RequestCertificate can't be limited to an ARN. The Deny statements below block other environments' resources.
  #checkov:skip=CKV_AWS_111:Same as above. Everything after create is pinned by ARN or the environment tag.
  for_each = local.apply_roles

  statement {
    sid       = "WebBucket"
    actions   = local.web_bucket_write_actions
    resources = ["arn:aws:s3:::steel-ledger-${each.value.env}-web"]
  }

  # See docs/gotchas.md
  statement {
    sid       = "WebCdnCreate"
    actions   = local.web_cdn_create_actions
    resources = ["*"]

    condition {
      test     = "StringEquals"
      variable = "aws:RequestedRegion"
      values   = [var.aws_region]
    }
  }

  statement {
    sid       = "WebCdn"
    actions   = local.web_cdn_manage_actions
    resources = ["arn:aws:cloudfront::${local.account_id}:distribution/*"]

    condition {
      test     = "StringEquals"
      variable = "aws:RequestedRegion"
      values   = [var.aws_region]
    }
  }

  statement {
    sid       = "WebCdnUntaggable"
    actions   = local.web_untaggable_actions
    resources = local.web_untaggable_arns[each.value.env]
  }

  # Redirect function
  dynamic "statement" {
    for_each = each.value.env == "prod" ? [1] : []

    content {
      sid       = "WebRedirectCreate"
      actions   = ["cloudfront:CreateFunction"]
      resources = ["*"]
    }
  }

  dynamic "statement" {
    for_each = each.value.env == "prod" ? [1] : []

    content {
      sid = "WebRedirect"
      actions = [
        "cloudfront:UpdateFunction",
        "cloudfront:PublishFunction",
        "cloudfront:DeleteFunction",
      ]
      resources = ["arn:aws:cloudfront::${local.account_id}:function/steel-ledger-prod-web-*"]
    }
  }

  # Certificates
  statement {
    sid       = "CertRequest"
    actions   = ["acm:RequestCertificate"]
    resources = ["*"]

    condition {
      test     = "ForAllValues:StringLike"
      variable = "acm:DomainNames"
      values   = local.web_dns[each.value.env].cert_names
    }

    condition {
      test     = "StringEquals"
      variable = "aws:RequestedRegion"
      values   = [var.aws_region]
    }
  }

  statement {
    sid       = "CertManage"
    actions   = local.cert_write_actions
    resources = ["arn:aws:acm:${var.aws_region}:${local.account_id}:certificate/*"]
  }

  # DNS records
  statement {
    sid       = "DnsRecords"
    actions   = ["route53:ChangeResourceRecordSets"]
    resources = [local.web_dns[each.value.env].zone_arn]

    condition {
      test     = "ForAllValues:StringLike"
      variable = "route53:ChangeResourceRecordSetsNormalizedRecordNames"
      values   = local.web_dns[each.value.env].record_names
    }

    condition {
      test     = "ForAllValues:StringEquals"
      variable = "route53:ChangeResourceRecordSetsRecordTypes"
      values   = ["A", "AAAA", "CNAME"]
    }
  }
}

# See docs/adr/0011-dns-and-static-web-hosting.md
data "aws_iam_policy_document" "ci_infra_tag_guards" {
  for_each = local.apply_roles

  # See docs/gotchas.md
  statement {
    sid       = "NotOtherEnvironments"
    effect    = "Deny"
    actions   = local.tag_guarded_actions
    resources = ["*"]

    condition {
      test     = "Null"
      variable = "aws:ResourceTag/Environment"
      values   = ["false"]
    }

    condition {
      test     = "StringNotEquals"
      variable = "aws:ResourceTag/Environment"
      values   = [each.value.env]
    }
  }

  statement {
    sid       = "NoCreatingOtherEnvironments"
    effect    = "Deny"
    actions   = local.tag_guarded_actions
    resources = ["*"]

    condition {
      test     = "Null"
      variable = "aws:RequestTag/Environment"
      values   = ["false"]
    }

    condition {
      test     = "StringNotEquals"
      variable = "aws:RequestTag/Environment"
      values   = [each.value.env]
    }
  }
}

resource "aws_iam_policy" "ci_infra_write" {
  for_each = local.infra_apply_roles

  name   = "steel-ledger-${each.value.env}-infra-write"
  policy = data.aws_iam_policy_document.ci_infra_write[each.key].json
}

resource "aws_iam_role_policy_attachment" "ci_infra_write" {
  for_each = local.infra_apply_roles

  role       = aws_iam_role.ci[each.key].name
  policy_arn = aws_iam_policy.ci_infra_write[each.key].arn
}

resource "aws_iam_policy" "ci_web_write" {
  for_each = local.apply_roles

  name   = "steel-ledger-${each.value.env}-web-write"
  policy = data.aws_iam_policy_document.ci_web_write[each.key].json
}

resource "aws_iam_role_policy_attachment" "ci_web_write" {
  for_each = local.apply_roles

  role       = aws_iam_role.ci[each.key].name
  policy_arn = aws_iam_policy.ci_web_write[each.key].arn
}

resource "aws_iam_policy" "ci_infra_tag_guards" {
  for_each = local.apply_roles

  name   = "steel-ledger-${each.value.env}-infra-tag-guards"
  policy = data.aws_iam_policy_document.ci_infra_tag_guards[each.key].json
}

resource "aws_iam_role_policy_attachment" "ci_infra_tag_guards" {
  for_each = local.apply_roles

  role       = aws_iam_role.ci[each.key].name
  policy_arn = aws_iam_policy.ci_infra_tag_guards[each.key].arn
}
