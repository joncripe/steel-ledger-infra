# CLAUDE.md

## What this repo is
Terraform for all AWS infra behind **The Steel Ledger**: DNS for `steelledger.app`, networking, RDS, Secrets Manager, S3 + CloudFront hosting for the web client, CI identity and the EC2 Mac dev-environment module. Planned: ECS Fargate for the API (TSL-18).

## Where the "why" lives
- Overview: [README](./README.md)
- Project scope, plan and repo map: [`docs/scope.md`](./docs/scope.md)
- Infra decisions: [`/docs/adr`](./docs/adr)
- Jira: project `TSL`. Infra tickets sit under epic `TSL-39` (Platform & CI/CD).

## Stack
Terraform, AWS. State: S3 backend with native locking (`use_lockfile`), no DynamoDB table. Reusable modules in `modules/` (`network`, `database`, `static-site`, `ec2-mac-dev`), called from the env roots with that env's settings as committed values (CI never sees tfvars).

## Used by
`steel-ledger-web` deploys to the hosting provisioned here, and `steel-ledger-api` will run on it. All three app repos call the shared Claude review workflow.

## Conventions
- `terraform plan` before every `apply`, no exceptions, even solo
- New infra decision? Add an ADR to `/docs/adr`
- New root folder? Add it to `.github/terraform-roots.json`; its state key must sit under `<env>/` (ADR 0008)
- New resource type in an env? Add its write permissions to `bootstrap/ci-policies.tf` first (hand-applied)
- Public repo: CI never prints full plans, state or tfvars, only summaries
- Site files aren't in Terraform: `steel-ledger-web`'s CI uploads them (ADR 0011)
- Apply roles' write permissions are managed policies, because inline ones hit IAM's 10,240-byte per-role cap
- Pin GitHub Actions to a full commit SHA, with the version in a comment. Exception: our own shared workflows are called from `main`

## CI (ADR 0008, 0009)
- PR: fmt, validate, tflint, checkov (inline `#checkov:skip` with a reason), plus a summary-only plan comment per root
- Merge to main: auto-applies `dev`. `stage`/`prod`: Actions → Terraform apply → Run workflow
- Roles: `steel-ledger-<env>-plan` (PRs, main) and `-apply` (only inside that GitHub Environment; stage and prod also require `main`). Bootstrap has plan only
