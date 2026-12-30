# See docs/adr/0014-api-hosting.md

locals {
  api = { for env in local.environments : env => {
    cluster_arn          = "arn:aws:ecs:${var.aws_region}:${local.account_id}:cluster/steel-ledger-${env}"
    service_arn          = "arn:aws:ecs:${var.aws_region}:${local.account_id}:service/steel-ledger-${env}/steel-ledger-${env}-api"
    task_arn             = "arn:aws:ecs:${var.aws_region}:${local.account_id}:task/steel-ledger-${env}/*"
    task_definition_arn  = "arn:aws:ecs:${var.aws_region}:${local.account_id}:task-definition/steel-ledger-${env}-api:*"
    log_group_arn        = "arn:aws:logs:${var.aws_region}:${local.account_id}:log-group:/ecs/steel-ledger-${env}-api"
    boundary_policy_name = "steel-ledger-${env}-api-boundary"
    hostname             = env == "prod" ? "api.${local.domain}" : "api.${env}.${local.domain}"

    role_arns = [
      "arn:aws:iam::${local.account_id}:role/steel-ledger-${env}-api-task",
      "arn:aws:iam::${local.account_id}:role/steel-ledger-${env}-api-execution",
    ]
  } }

  # Gateway and service discovery writes
  gateway_write_actions = [
    "apigateway:POST",
    "apigateway:PUT",
    "apigateway:PATCH",
    "apigateway:DELETE",
  ]

  discovery_write_actions = [
    "servicediscovery:CreatePrivateDnsNamespace",
    "servicediscovery:DeleteNamespace",
    "servicediscovery:CreateService",
    "servicediscovery:UpdateService",
    "servicediscovery:DeleteService",
  ]
}

resource "aws_iam_service_linked_role" "ecs" {
  aws_service_name = "ecs.amazonaws.com"
}

resource "aws_iam_service_linked_role" "api_gateway" {
  aws_service_name = "ops.apigateway.amazonaws.com"
}

# API hosting writes
data "aws_iam_policy_document" "ci_api_write" {
  for_each = local.infra_apply_roles

  # Containers
  statement {
    sid = "Containers"
    actions = [
      "ecs:CreateCluster",
      "ecs:UpdateCluster",
      "ecs:UpdateClusterSettings",
      "ecs:DeleteCluster",
      "ecs:RegisterTaskDefinition",
      "ecs:CreateService",
      "ecs:UpdateService",
      "ecs:DeleteService",
      "ecs:TagResource",
      "ecs:UntagResource",
    ]
    resources = [
      local.api[each.value.env].cluster_arn,
      local.api[each.value.env].service_arn,
      local.api[each.value.env].task_definition_arn,
    ]
  }

  # API log group
  statement {
    sid = "ApiLogGroup"
    actions = [
      "logs:CreateLogGroup",
      "logs:DeleteLogGroup",
      "logs:PutRetentionPolicy",
      "logs:DeleteRetentionPolicy",
      "logs:TagResource",
      "logs:UntagResource",
    ]
    resources = [
      local.api[each.value.env].log_group_arn,
      "${local.api[each.value.env].log_group_arn}:*",
    ]
  }

  # API roles
  statement {
    sid       = "ApiRolesInsideBoundary"
    actions   = ["iam:CreateRole", "iam:PutRolePolicy", "iam:DeleteRolePolicy"]
    resources = local.api[each.value.env].role_arns

    condition {
      test     = "StringEquals"
      variable = "iam:PermissionsBoundary"
      values   = [aws_iam_policy.api_boundary[each.value.env].arn]
    }
  }

  statement {
    sid       = "ApiRoles"
    actions   = ["iam:DeleteRole", "iam:TagRole", "iam:UntagRole"]
    resources = local.api[each.value.env].role_arns
  }

  statement {
    sid       = "PassApiRoles"
    actions   = ["iam:PassRole"]
    resources = local.api[each.value.env].role_arns

    condition {
      test     = "StringEquals"
      variable = "iam:PassedToService"
      values   = ["ecs-tasks.amazonaws.com"]
    }
  }

  # API Gateway
  statement {
    sid     = "GatewayCreate"
    actions = ["apigateway:POST", "apigateway:PUT"]
    resources = [
      "arn:aws:apigateway:${var.aws_region}::/apis",
      "arn:aws:apigateway:${var.aws_region}::/vpclinks",
      "arn:aws:apigateway:${var.aws_region}::/domainnames",
      "arn:aws:apigateway:${var.aws_region}::/tags/*",
    ]
  }

  statement {
    sid     = "Gateway"
    actions = local.gateway_write_actions
    resources = [
      "arn:aws:apigateway:${var.aws_region}::/apis/*",
      "arn:aws:apigateway:${var.aws_region}::/vpclinks/*",
      "arn:aws:apigateway:${var.aws_region}::/domainnames/${local.api[each.value.env].hostname}",
      "arn:aws:apigateway:${var.aws_region}::/domainnames/${local.api[each.value.env].hostname}/*",
    ]
  }

  # See docs/gotchas.md
  statement {
    sid     = "GatewayTags"
    actions = ["apigateway:TagResource"]
    resources = [
      "arn:aws:apigateway:${var.aws_region}::/apis/*",
      "arn:aws:apigateway:${var.aws_region}::/vpclinks",
      "arn:aws:apigateway:${var.aws_region}::/vpclinks/*",
    ]
  }

  statement {
    sid       = "GatewayUntag"
    actions   = ["apigateway:DELETE"]
    resources = ["arn:aws:apigateway:${var.aws_region}::/tags/*"]
  }

  statement {
    sid     = "GatewayCertificate"
    actions = ["apigateway:AddCertificateToDomain", "apigateway:RemoveCertificateFromDomain"]
    resources = [
      "arn:aws:apigateway:${var.aws_region}::/domainnames",
      "arn:aws:apigateway:${var.aws_region}::/domainnames/${local.api[each.value.env].hostname}",
    ]
  }

  # Service discovery
  statement {
    sid       = "ServiceDiscovery"
    actions   = concat(local.discovery_write_actions, ["servicediscovery:TagResource", "servicediscovery:UntagResource"])
    resources = ["*"]

    condition {
      test     = "StringEquals"
      variable = "aws:RequestedRegion"
      values   = [var.aws_region]
    }
  }

  # See docs/adr/0014-api-hosting.md
  statement {
    sid       = "ServiceDiscoveryZone"
    actions   = ["route53:CreateHostedZone", "route53:DeleteHostedZone"]
    resources = ["*"]

    condition {
      test     = "Bool"
      variable = "aws:ViaAWSService"
      values   = ["true"]
    }
  }
}

resource "aws_iam_policy" "ci_api_write" {
  for_each = local.infra_apply_roles

  name   = "steel-ledger-${each.value.env}-api-write"
  policy = data.aws_iam_policy_document.ci_api_write[each.key].json
}

resource "aws_iam_role_policy_attachment" "ci_api_write" {
  for_each = local.infra_apply_roles

  role       = aws_iam_role.ci[each.key].name
  policy_arn = aws_iam_policy.ci_api_write[each.key].arn
}
