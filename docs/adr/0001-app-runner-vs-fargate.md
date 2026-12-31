# ADR 0001: App Runner over Fargate for Vapor compute

## Status
Superseded by [ADR 0014](0014-api-hosting.md). App Runner stopped taking new customers on April 30, 2026 ([AWS's notice](https://aws.amazon.com/apprunner/)), so the API runs on ECS Fargate instead. ADR 0014 covers how, and what it costs. [ADR 0010](0010-vpc-no-nat-and-rds.md) designs the network around it. Kept here as the record of the original choice.

## Context
Vapor needs a container host on AWS. Two real options: AWS App Runner (fully managed, minimal Terraform) or ECS Fargate (serverless containers, but requires provisioning a cluster, task definition, service, ALB, and VPC networking directly).

## Decision
App Runner.

## Consequences
App Runner needs far less Terraform: no ECS cluster, task definitions, load balancer, or VPC design up front. The estimate for a first deployment was roughly 1-2 hours, against 6-10 hours for a first Fargate deployment.

Trade-off: less control over networking, scaling and load balancing than ECS gives, and a smaller set of AWS building blocks in the project.
