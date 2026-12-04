# ADR 0002: AWS over Azure

## Status
Accepted

## Context
The project needs a cloud provider for managed Postgres, container hosting, object storage, and infrastructure as code. Azure was the faster path: the developer already works with it day to day. AWS was less familiar, which means a slower start, but it adds hands-on experience with a second major cloud.

## Decision
AWS.

## Consequences
Building on AWS means learning its versions of concepts already familiar from Azure: IAM roles and policies instead of Azure RBAC role assignments, VPCs and security groups instead of VNets and NSGs, and RDS instead of Azure Database for PostgreSQL. The patterns in this repo (Terraform remote state, OIDC federation for CI, least-privilege deploy roles, environment promotion from `main`) carry over between the two clouds.

Trade-off: a slower start than Azure would have given, and some early mistakes that come with an unfamiliar provider.
