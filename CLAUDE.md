# CLAUDE.md

## What this repo is
Terraform for all AWS infra behind **The Steel Ledger**: DNS for `steelledger.app`, networking, RDS, Secrets Manager, S3 + CloudFront hosting for the web client, ECS Fargate + API Gateway hosting for the API (dev only so far), CI identity and the EC2 Mac dev-environment module.

## Where the "why" lives
- Overview: [README](./README.md)
- Project scope, plan, repo map and contracts: [`docs/scope.md`](./docs/scope.md)
- Infra decisions: [`/docs/adr`](./docs/adr)
- Checks, comments and folder rules: [`docs/deterministic-guardrails.md`](./docs/deterministic-guardrails.md)
- Facts the code can't show: [`docs/gotchas.md`](./docs/gotchas.md)
- Jira: project `TSL`. Infra tickets sit under epic `TSL-39` (Platform & CI/CD).

## Stack
Terraform, AWS. State: S3 backend with native locking (`use_lockfile`), no DynamoDB table. Reusable modules in `modules/` (`network`, `database`, `api-service`, `static-site`, `ec2-mac-dev`), called from the env roots with that env's settings as committed values (CI never sees tfvars).

## Used by
The app repos, only through the [contracts](./docs/scope.md#contracts).

## Conventions
- `terraform plan` before every `apply`, no exceptions, even solo
- Checks, branches, commits and ADRs: [CONTRIBUTING.md](./.github/CONTRIBUTING.md)
- Docs here cover this repo only. For another repo, link to the [contract](./docs/scope.md#contracts) instead of describing its stack
- New resource type in an env? Add its write permissions to `bootstrap/` first (hand-applied)
- CI can only create networks and databases in the envs listed in `infra_envs` (`bootstrap/ci-policies.tf`), currently just `dev`
- API task settings are Terraform's, the running image is `steel-ledger-api`'s CI's. A settings change goes live on the next API deploy (ADR 0014)
- Public repo: CI never prints full plans, state or tfvars, only summaries
- Site files aren't in Terraform: `steel-ledger-web`'s CI uploads them (ADR 0011)
- Apply roles' write permissions are managed policies, because inline ones hit IAM's 10,240-byte per-role cap

## CI (ADR 0008, 0009)
- PR: fmt, validate, tflint, conventions (`node scripts/lint.mjs`), Pebble's Git and comment rules ([command](./.github/CONTRIBUTING.md#pull-requests)), checkov (inline `#checkov:skip` with a reason), plus a summary-only plan comment per root
- Merge to main: auto-applies `dev`. `stage`/`prod`: Actions → Terraform apply → Run workflow
- A merged change to a shared workflow (`workflow_call`) reaches the app repos only after a release: Actions → Release → Run workflow (ADR 0013)
- Roles: `steel-ledger-<env>-plan` (PRs, main) and `-apply` (only inside that GitHub Environment; stage and prod also require `main`). Bootstrap has plan only
