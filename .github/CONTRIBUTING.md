# Contributing

## Branch naming
One branch per Jira ticket, named after the key (e.g. `TSL-43`). Small changes with no ticket use `type/short-description`, e.g. `fix/security-group-rule`, `docs/readme`.

## Commits
Ticket work is one commit with the key and a brief title: `TSL-123 Brief title`. Anything else gets a past-tense title and one commit per logical change. No body on either.

## Pull requests
- Before pushing, run `terraform fmt -recursive`, `node scripts/lint.mjs` and Pebble's check: `npx "github:mostlybirds/pebble#d7642baa3a7bf4d3fb253dbff7d24a8943812b0e" rules` (needs Node.js 24 or newer). CI runs these and the rest. Keep that commit the same as the one in `pebble.yml`.
- Fill out the PR template.
- Start the description with "In this PR I:" and a short list. `pebble / check` looks at that, the branch name, the commit titles and the comments in Terraform, Python and YAML files.
- Claude reviews a PR once, when it opens or leaves draft. Close and reopen it to get another review.
- `main` is protected. fmt, conventions, `pebble / check`, validate, tflint, Checkov and plan must pass before merge.
- Read the plan comment for every root before merging. dev applies on merge.
- New infra decision? Add an ADR to [`docs/adr`](../docs/adr), don't only describe it in a PR.
- New root folder? Add it to `.github/terraform-roots.json`. Its state key must sit under `<env>/` (ADR 0008).
- New resource type in an environment? Add its write permissions to `bootstrap/` first, and apply it by hand. A feature with many gets its own `<name>-permissions.tf`; the rest go in `ci-policies.tf`.
- Public repo: never print full plans, state or tfvars in CI output, only summaries.

## Releasing shared workflows

The app repos call the shared workflows as `@v1`, a tag that moves to each new `v1.x.y` release ([ADR 0013](../docs/adr/0013-shared-workflow-releases.md)). To release what's on `main`, use Actions > Release > Run workflow and pick:

- **Patch:** a fix.
- **Minor:** new behavior that callers get without changing anything.
- **Major:** callers have to edit their own files. It creates a new tag, such as `v2`, and leaves `v1` alone.

If a run fails, re-run it. If its version is already on the Releases page, point `v1` at that version with the commands below instead.

### Rolling back

As the admin, point `v1` at the last good version, here `v1.0.0`:

```
git fetch --force origin tag v1.0.0
git push --force origin v1.0.0:refs/tags/v1
```

The next release moves `v1` forward again, so fix `main` first.

### Replacing the deploy key

The Release workflow pushes tags with a write deploy key, stored only as `RELEASE_DEPLOY_KEY` in the `release` environment. If it's lost, add a new one and update the secret. If it leaked, delete it from Settings > Deploy keys first, then replace the `ANTHROPIC_API_KEY` too.

## Review
Solo for now: self-review before merge. [CODEOWNERS](CODEOWNERS) requests review automatically once a second contributor joins.
