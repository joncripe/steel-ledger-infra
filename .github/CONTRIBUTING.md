# Contributing

## Branch naming
One branch per Jira ticket, named after the key (e.g. `TSL-43`). Small changes with no ticket use `type/short-description`, e.g. `fix/security-group-rule`, `docs/readme`.

## Commits
Ticket work is one commit with the key and a brief title: `TSL-123 Brief title`. Anything else gets a past-tense title and one commit per logical change. No body on either.

## Pull requests
- Before pushing, run `terraform fmt -recursive` and `node scripts/lint.mjs`. CI runs these and the rest.
- Fill out the PR template.
- `main` is protected. fmt, conventions, validate, tflint, Checkov and plan must pass before merge.
- Read the plan comment for every root before merging. dev applies on merge.
- New infra decision? Add an ADR to [`docs/adr`](../docs/adr), don't only describe it in a PR.
- New root folder? Add it to `.github/terraform-roots.json`. Its state key must sit under `<env>/` (ADR 0008).
- New resource type in an environment? Add its write permissions to `bootstrap/ci-policies.tf` first, and apply bootstrap by hand.
- Public repo: never print full plans, state or tfvars in CI output, only summaries.

## Review
Solo for now: self-review before merge. [CODEOWNERS](CODEOWNERS) requests review automatically once a second contributor joins.
