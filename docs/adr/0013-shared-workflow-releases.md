# ADR 0013: Versioned releases for shared workflows

## Status
Accepted

## Context
The api, ios and web repos call this repo's Claude review workflow. They called it from `main`, so a change to it reached all three as soon as it merged, and there was no earlier version to go back to. It runs with the Anthropic API key and write access to PRs, so what reaches those repos matters.

## Decision
- **Callers use a major version**, such as `@v1`, instead of `main`. A change to a shared workflow reaches the other repos only when someone runs the Release workflow. This repo's own PRs run the copy in the repo, so a change can be tried here first.
- **`@v1`, not a SHA.** Other people's actions stay pinned to a SHA, because their owners can move their tags. We control who can move ours, and a fix reaches every repo without a PR in each.
- **Chickadee is pinned to a SHA in this repo, api and web.** AWS trusts jobs in all three: here with the Terraform plan and apply roles (ADR 0008), and in api and web with their deploy roles ([`deploy-trust.tf`](../../bootstrap/deploy-trust.tf)). The job that calls Chickadee can request an AWS login (`id-token: write`), so a moved tag could run code that gets one of those roles. At first only this repo was pinned, and api and web were missed. iOS has no AWS role, so it stays on `@v1`.
- **Versions cover the shared workflows**, including any added later. They don't cover the Terraform, which still ships on merge and by promotion (ADR 0009).
- **Published versions are immutable releases**, so a tag like `v1.0.0` can't be moved and its number can't be used again. `v1` is a plain tag with no release of its own, because a release would lock it.
- **Only the admin and deploy keys can create, move or delete `v*` tags**, through a tag ruleset. The Release workflow pushes them with a write deploy key held in the `release` environment, which only allows `main`. It doesn't use `GITHUB_TOKEN` for this, because letting that past the ruleset would let every workflow here move the tags.
- **Version tag, then release, then `v1`**, so the workflow never points `v1` at an unpublished version.
- **Rollback moves `v1`** back to an earlier version, by hand ([steps](../../.github/CONTRIBUTING.md#rolling-back)).

## Consequences
Merging a workflow change no longer touches the app repos, and undoing a bad release is moving one tag. The cost is one more step to ship a workflow change.

Trade-offs:
- A bad release reaches every caller at once. There's no staged rollout.
- A write deploy key can do more than move tags. It can push to any branch except `main`, so a leaked one could run workflows with this repo's secrets and dev's apply role.
- Repos that pin Chickadee get its fixes only when someone updates the SHA.
- Only the newest major gets patches. Callers on an older one have to move up.
- This repo doesn't call the workflow the way the app repos do, so a change to the secrets or inputs they pass isn't tested until it's released.
