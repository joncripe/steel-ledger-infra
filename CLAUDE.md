# CLAUDE.md

## What this repo is
Terraform for all AWS infra behind **The Steel Ledger**: networking, RDS, Secrets Manager, CI identity and the EC2 Mac dev-environment module. Planned: S3 + CloudFront for the web client (TSL-43) and ECS Fargate for the API (TSL-18).

## Where the "why" lives
- Overview, built vs planned: [README](./README.md)
- Infra decisions: [`/docs/adr`](./docs/adr)
- Jira: project `TSL`. Infra tickets sit under epic `TSL-39` (Platform & CI/CD). The Confluence scope page is gone; TSL-52 rebuilds it in the repo.

## Stack
Terraform, AWS. State: S3 backend with native locking (`use_lockfile`), no DynamoDB table. Reusable modules in `modules/` (`network`, `database`, `ec2-mac-dev`), called from `environments/dev` and `environments/dev-mac` with that env's settings as committed values (CI never sees tfvars). `stage` and `prod` are empty so far.

## Used by
`steel-ledger-api` and `steel-ledger-ios` depend on resources provisioned here. Their CLAUDE.md files link back to this repo rather than duplicating infra details.

## Conventions
- `terraform plan` before every `apply`, no exceptions, even solo
- New infra decision? Add an ADR to `/docs/adr`
- New root folder? Add it to `.github/terraform-roots.json`; its state key must sit under `<env>/` (ADR 0008)
- New resource type in an env? Add its write permissions to `bootstrap/ci-policies.tf` first (hand-applied)
- Public repo: CI never prints full plans, state or tfvars, only summaries

## CI (ADR 0008, 0009)
- PR: fmt, validate, tflint, checkov (inline `#checkov:skip` with a reason), plus a summary-only plan comment per root
- Merge to main: auto-applies `dev`. `stage`/`prod`: Actions → Terraform apply → Run workflow
- Roles: `steel-ledger-<env>-plan` (PRs, main) and `-apply` (only inside that GitHub Environment). Bootstrap has plan only

## Current status
`bootstrap/` is live: S3 state bucket (with version cleanup), GitHub OIDC provider, 7 CI roles (`bootstrap-plan`, `{dev,stage,prod}-{plan,apply}`), and ECR repo `steel-ledger-api`. TSL-8 added to bootstrap: `dev-apply` write permissions for VPC/RDS, and a $25/mo Budgets alert (email read from SSM `/steel-ledger/budget-alert-email`).

`environments/dev` has the VPC (public/private subnets in 2 AZs, no NAT, empty `api` SG for TSL-18) and RDS Postgres 18 (db.t4g.micro, RDS-managed password in Secrets Manager). See ADR 0010, including the public-subnet-tasks risk to revisit before prod has real users. `environments/{stage,prod}` are still empty. The EC2 Mac lives in `environments/dev-mac`: built and verified, then torn down, and off in CI until TSL-44. `Infra health` runs a nightly OIDC check. ECS Fargate + ALB (TSL-18) not started.
