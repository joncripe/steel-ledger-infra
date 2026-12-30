# See docs/adr/0014-api-hosting.md

locals {
  api_name       = "${var.name}-api"
  container_name = "api"
  container_port = 8000

  # See docs/scope.md
  environment = {
    DATABASE_URL        = "postgresql+psycopg://${var.database.address}:${var.database.port}/${var.database.name}?sslmode=verify-full&sslrootcert=/app/rds-global-bundle.pem"
    DATABASE_SECRET_ARN = var.database.secret_arn
  }

  health_check = "import urllib.request; urllib.request.urlopen('http://127.0.0.1:${local.container_port}/health', timeout=3)"
}

data "aws_region" "current" {}

data "aws_ecr_repository" "api" {
  name = "steel-ledger-api"
}

data "aws_ecr_image" "first" {
  repository_name = data.aws_ecr_repository.api.name
  image_tag       = var.first_image_tag
}

# --- Cluster -----------------------------------------------------------------

resource "aws_ecs_cluster" "this" {
  #checkov:skip=CKV_AWS_65:No Container Insights. It bills per metric, about as much as the task itself, and nothing reads it yet (ADR 0014).
  name = var.name
}

# --- Task --------------------------------------------------------------------

resource "aws_cloudwatch_log_group" "api" {
  #checkov:skip=CKV_AWS_158:Default CloudWatch encryption is enough for app logs; a KMS key adds cost and a key policy for a solo project.
  #checkov:skip=CKV_AWS_338:Short retention on purpose: these logs are for debugging, not audit, and storage bills per GB.
  name              = "/ecs/${local.api_name}"
  retention_in_days = 7
}

resource "aws_ecs_task_definition" "api" {
  family                   = local.api_name
  requires_compatibilities = ["FARGATE"]
  network_mode             = "awsvpc"
  cpu                      = 256
  memory                   = 512
  execution_role_arn       = aws_iam_role.execution.arn
  task_role_arn            = aws_iam_role.task.arn

  # See docs/adr/0014-api-hosting.md
  skip_destroy = true

  runtime_platform {
    operating_system_family = "LINUX"
    cpu_architecture        = "ARM64"
  }

  container_definitions = jsonencode([{
    name                   = local.container_name
    image                  = data.aws_ecr_image.first.image_uri
    essential              = true
    readonlyRootFilesystem = true
    environment            = [for key, value in local.environment : { name = key, value = value }]

    portMappings = [{
      containerPort = local.container_port
      hostPort      = local.container_port
      protocol      = "tcp"
    }]

    healthCheck = {
      command     = ["CMD", "python", "-c", local.health_check]
      interval    = 10
      timeout     = 5
      retries     = 3
      startPeriod = 30
    }

    logConfiguration = {
      logDriver = "awslogs"
      options = {
        awslogs-group         = aws_cloudwatch_log_group.api.name
        awslogs-region        = data.aws_region.current.name
        awslogs-stream-prefix = local.container_name
      }
    }
  }])
}

# --- Service -----------------------------------------------------------------

resource "aws_ecs_service" "api" {
  #checkov:skip=CKV_AWS_333:Tasks need a public IP to reach AWS without a NAT Gateway. Their security group only lets the VPC link in (ADR 0010).
  name            = local.api_name
  cluster         = aws_ecs_cluster.this.id
  task_definition = aws_ecs_task_definition.api.arn
  desired_count   = 1
  launch_type     = "FARGATE"

  deployment_circuit_breaker {
    enable   = true
    rollback = true
  }

  network_configuration {
    subnets          = var.subnet_ids
    security_groups  = [var.security_group_id]
    assign_public_ip = true
  }

  service_registries {
    registry_arn   = aws_service_discovery_service.api.arn
    container_name = local.container_name
    container_port = local.container_port
  }

  # See docs/adr/0014-api-hosting.md
  lifecycle {
    ignore_changes = [task_definition]
  }

  depends_on = [
    aws_iam_role_policy.execution,
    aws_iam_role_policy.task,
    aws_vpc_security_group_egress_rule.api_https,
  ]
}

# --- Service discovery -------------------------------------------------------

resource "aws_service_discovery_private_dns_namespace" "this" {
  name        = "${var.name}.internal"
  description = "Where API Gateway finds the running API tasks"
  vpc         = var.vpc_id
}

resource "aws_service_discovery_service" "api" {
  name = local.container_name

  dns_config {
    namespace_id = aws_service_discovery_private_dns_namespace.this.id

    # See https://docs.aws.amazon.com/apigateway/latest/developerguide/http-api-develop-integrations-private.html
    dns_records {
      type = "SRV"
      ttl  = 10
    }
  }

  health_check_custom_config {
    failure_threshold = 1
  }
}
