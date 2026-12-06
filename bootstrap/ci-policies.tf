# What each CI role (github-oidc.tf) is allowed to do. See ADR 0008.
#
#   every role - read AWS config (ReadOnlyAccess), but only its own state
#                file, and no secret values or log contents (guardrails below).
#   apply only - also write its own state file and lock.
#   infra apply - also build that env's VPC + database (TSL-8) and its static
#                 web site + DNS records (TSL-43). Only envs listed in
#                 local.infra_envs get this.
#
# No role can ever change the DNS zones themselves or the domain
# registration (dns.tf): those are hand-applied only.
#
# Each ticket that adds resources to an environment adds just the write
# permissions it needs here, reviewed and applied by hand.

data "aws_caller_identity" "current" {}

locals {
  state_bucket_arn = aws_s3_bucket.tf_state.arn
  account_id       = data.aws_caller_identity.current.account_id

  apply_roles = { for k, r in local.ci_roles : k => r if r.access == "apply" }

  # Environments whose apply role may build real resources. stage and prod
  # join when their folders get code (they're still empty).
  infra_envs        = ["dev"]
  infra_apply_roles = { for k, r in local.apply_roles : k => r if contains(local.infra_envs, r.env) }

  # env => its DNS subzone name, e.g. dev => "dev.steelledger.app" (dns.tf).
  env_zone_names = { for env in local.env_subzones : env => "${env}.${local.domain}" }

  # modules/network: VPC, subnets, internet gateway, route tables, the S3
  # gateway endpoint and security groups.
  #
  # Deliberately missing: ec2:CreateNatGateway and ec2:AllocateAddress.
  # The design has no NAT (ADR 0010), so CI can't add one by accident.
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

  # modules/database: the instance, its subnet group and parameter group.
  database_write_actions = [
    "rds:CreateDBInstance",
    "rds:ModifyDBInstance",
    "rds:DeleteDBInstance",
    "rds:RebootDBInstance",
    # No rds:CreateDBSnapshot: dev skips the final snapshot on delete. Add
    # it when stage/prod join infra_envs (their DBs keep a final snapshot).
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

  # modules/static-site: the web bucket's settings. (Each Delete* call on a
  # bucket setting is authorized by its Put* action, e.g. removing the
  # public access block needs s3:PutBucketPublicAccessBlock.)
  # No s3:PutObject: CI never uploads site files (TSL-46 adds that).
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

  # modules/static-site: the CDN in front of the bucket.
  # Origin access control (OAC) = the identity CloudFront signs its bucket
  # requests with, so the bucket can stay private.
  # CloudFront's Create calls can't be limited to an ARN (the ID doesn't
  # exist yet and IAM doesn't match them), so they get their own statement
  # with "*". Everything after create can be pinned to this account.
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
    "cloudfront:UpdateOriginAccessControl",
    "cloudfront:DeleteOriginAccessControl",
    "cloudfront:UpdateResponseHeadersPolicy",
    "cloudfront:DeleteResponseHeadersPolicy",
  ]

  web_cdn_write_actions = concat(local.web_cdn_create_actions, local.web_cdn_manage_actions)

  # TLS certs. Requesting one is a separate statement below, limited to the
  # env's own names.
  cert_write_actions = [
    "acm:DeleteCertificate",
    "acm:AddTagsToCertificate",
    "acm:RemoveTagsFromCertificate",
  ]

  # Every write above that the "not another env's tag" Denies cover.
  tag_guarded_actions = concat(
    local.network_write_actions,
    local.database_write_actions,
    local.web_bucket_write_actions,
    local.web_cdn_write_actions,
    ["acm:RequestCertificate"],
    local.cert_write_actions,
  )
}

# Baseline: see every resource's settings, so `plan` can compare code to AWS.
resource "aws_iam_role_policy_attachment" "ci_read" {
  for_each = local.ci_roles

  role       = aws_iam_role.ci[each.key].name
  policy_arn = "arn:aws:iam::aws:policy/ReadOnlyAccess"
}

# ReadOnlyAccess reads too much. These denies carve out data, not settings.
# An explicit Deny always beats an Allow, so nothing attached later can undo
# them by accident.
data "aws_iam_policy_document" "ci_guardrails" {
  for_each = local.ci_roles

  # State files hold every resource's attributes, sometimes including
  # passwords. A role may only read objects under its own state prefix.
  # (NotResource = "everything except". This also blocks reading objects in
  # any other bucket, which CI has no reason to do.)
  statement {
    sid           = "OnlyOwnStateObjects"
    effect        = "Deny"
    actions       = ["s3:GetObject", "s3:GetObjectVersion"]
    not_resources = ["${local.state_bucket_arn}/${each.value.state_prefix}/*"]
  }

  # Seeing that a secret exists is fine; reading its value is not.
  # Revisit when an environment manages secret versions in Terraform.
  statement {
    sid       = "NoSecretValues"
    effect    = "Deny"
    actions   = ["secretsmanager:GetSecretValue", "secretsmanager:BatchGetSecretValue"]
    resources = ["*"]
  }

  # Same for logs: seeing that a log group exists (and its retention) is
  # fine; reading what's in it is not. App and database logs can hold user
  # data or credentials, and plan roles run on PRs in a public repo.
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

  # DNS foundations (dns.tf) are hand-applied only. CI may write ordinary
  # records inside a zone (infra-write, below), but never create, delete
  # or reconfigure a zone. Covers every zone, including ones made later.
  statement {
    sid    = "NoZoneChanges"
    effect = "Deny"
    actions = [
      "route53:CreateHostedZone",
      "route53:DeleteHostedZone",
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

  # NS and SOA records are a zone's wiring: they say which servers answer
  # for a name. Changing them can take a whole zone (or the whole domain)
  # offline, so they stay in dns.tf too. This also means CI can never
  # delegate a new subzone on its own.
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

  # The domain registration: no renewing, transferring, deleting, changing
  # contacts or name servers, or fetching the transfer auth code. Reading
  # it (Get*/List*) is still allowed so plan can check for drift.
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

# Apply roles: save state, and take/release the lock (use_lockfile writes a
# <key>.tflock object next to the state, then deletes it; ADR 0004).
# Reading state is already covered by ReadOnlyAccess + the guardrail.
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

# Infra apply roles: build their own environment's VPC, database, static web
# site, certificate and DNS records.
#
# EC2 and RDS permissions mostly can't be pinned to one resource ARN ahead
# of time (the IDs don't exist until create), so the allows use "*" limited
# to our region, and the Deny statements at the bottom keep each role off
# anything tagged as another environment. Every env's provider sets an
# Environment tag on everything it creates (default_tags).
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

  # Postgres logs go to a log group Terraform creates first, so it gets a
  # short retention instead of RDS's default of "keep forever".
  # RDS names it /aws/rds/instance/<db identifier>/postgresql, and the
  # database module names the instance steel-ledger-<env>.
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

  # manage_master_user_password: RDS creates the DB password as a secret
  # named rds!db-<id>, using the caller's permissions. CI never reads the
  # value (the NoSecretValues guardrail still applies).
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

  # The first RDS instance in an account creates the AWSServiceRoleForRDS
  # role (a helper role AWS uses to manage the DB's network interfaces).
  # This account doesn't have it yet.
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

  # --- Static web site (TSL-43) ---------------------------------------------

  # Only the env's own bucket. Bucket names are known ahead of time, so this
  # one is pinned by ARN. Must match the name modules/static-site builds.
  statement {
    sid       = "WebBucket"
    actions   = local.web_bucket_write_actions
    resources = ["arn:aws:s3:::steel-ledger-${each.value.env}-web"]
  }

  # CloudFront is global, but IAM sees its calls as us-east-1, so the region
  # condition still holds. Create can only use "*" (see web_cdn_create_actions);
  # the NoCreatingOtherEnvironments Deny still blocks a distribution tagged
  # for another env.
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

  # Changing or deleting what already exists is pinned to this account's
  # distributions, OACs and policies.
  statement {
    sid     = "WebCdn"
    actions = local.web_cdn_manage_actions
    resources = [
      "arn:aws:cloudfront::${local.account_id}:distribution/*",
      "arn:aws:cloudfront::${local.account_id}:origin-access-control/*",
      "arn:aws:cloudfront::${local.account_id}:response-headers-policy/*",
    ]

    condition {
      test     = "StringEquals"
      variable = "aws:RequestedRegion"
      values   = [var.aws_region]
    }
  }

  # Certs may only be requested for the env's own names: dev.steelledger.app
  # and anything under it (api.dev..., a future *.dev wildcard). CloudFront
  # only accepts certs from us-east-1, which is our region.
  statement {
    sid       = "CertRequest"
    actions   = ["acm:RequestCertificate"]
    resources = ["*"]

    condition {
      test     = "ForAllValues:StringLike"
      variable = "acm:DomainNames"
      values   = [local.env_zone_names[each.value.env], "*.${local.env_zone_names[each.value.env]}"]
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

  # Records only in the env's own subzone (dns.tf). This is the whole point
  # of the subzone: "dev may write in this one zone" is a single ARN. The
  # NoZoneWiringRecords guardrail still blocks NS/SOA inside it.
  # prod has no subzone; when it joins infra_envs, give it the apex zone
  # limited by route53:ChangeResourceRecordSetsNormalizedRecordNames
  # instead (ADR 0011). Until then, an env without a subzone fails here.
  statement {
    sid       = "DnsRecords"
    actions   = ["route53:ChangeResourceRecordSets"]
    resources = [aws_route53_zone.env[each.value.env].arn]
  }

}

# The environment-tag Denies for the allows above, in their own policy. Both
# policies are managed (not inline) because a role's inline policies share
# one 10,240-byte cap, and this role passed it once the web actions joined
# the lists. A managed policy has its own 6,144-byte cap, and a role can
# attach 10.
data "aws_iam_policy_document" "ci_infra_tag_guards" {
  for_each = local.infra_apply_roles

  # Guardrails: never touch, or create, something tagged as another env.
  # Untagged resources (and actions that don't support tags) aren't
  # matched, so these only ever block, never break, a normal apply.
  statement {
    sid       = "NotOtherEnvironments"
    effect    = "Deny"
    actions   = local.tag_guarded_actions
    resources = ["*"]

    condition {
      test     = "Null"
      variable = "aws:ResourceTag/Environment"
      values   = ["false"] # the tag exists...
    }

    condition {
      test     = "StringNotEquals"
      variable = "aws:ResourceTag/Environment"
      values   = [each.value.env] # ...and it's not this env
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

resource "aws_iam_policy" "ci_infra_tag_guards" {
  for_each = local.infra_apply_roles

  name   = "steel-ledger-${each.value.env}-infra-tag-guards"
  policy = data.aws_iam_policy_document.ci_infra_tag_guards[each.key].json
}

resource "aws_iam_role_policy_attachment" "ci_infra_tag_guards" {
  for_each = local.infra_apply_roles

  role       = aws_iam_role.ci[each.key].name
  policy_arn = aws_iam_policy.ci_infra_tag_guards[each.key].arn
}
