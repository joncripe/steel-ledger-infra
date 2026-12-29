# Scope

The Steel Ledger is a portal for an armored combat team, from event planning to armor lending. It starts small and grows the features the team asks for.

## The plan

**Web features first. The iOS pipeline comes early, the iOS features later.**

| Stage | What |
|---|---|
| Web portal MVP | Public team pages that need no login, then Google sign-in and a landing page for members |
| Team features | Whatever the team needs next, e.g. events, armor lending |
| iOS pipeline | A one-screen app with PR checks and TestFlight builds, all on GitHub's Mac runners. A [Rent-a-Mac](mac-setup.md) is there if one is needed. |
| iOS features | Same API, adds Sign in with Apple |

## Repos

| Repo | What |
|---|---|
| [steel-ledger-infra](https://github.com/joncripe/steel-ledger-infra) | AWS infrastructure and the CI that deploys it (this repo) |
| [steel-ledger-api](https://github.com/joncripe/steel-ledger-api) | REST API |
| [steel-ledger-web](https://github.com/joncripe/steel-ledger-web) | Web client |
| [steel-ledger-ios](https://github.com/joncripe/steel-ledger-ios) | iOS app |

See [the plan diagram](../README.md#the-plan) for how they connect.

## Contracts

The repos depend on each other only through these. Each repo's docs cover its own stack, so changing the API's language, for example, only touches the API repo.

| Who relies on whom | Contract |
|---|---|
| Web and iOS apps on the API | REST over HTTPS, at the [hostnames in ADR 0011](adr/0011-dns-and-static-web-hosting.md). Planned: an OpenAPI file in the API repo |
| Web app on infra | Built files go to the env's bucket through its deploy role. The site is served with the [security headers in ADR 0011](adr/0011-dns-and-static-web-hosting.md) |
| API on infra (planned) | One container image, promoted by tag ([ADR 0006](adr/0006-shared-ecr-registry.md)), with settings passed as environment variables |
| Every app repo on infra | The shared [Claude review workflow](../.github/workflows/claude-review.yml), called by major version, such as `@v1` ([ADR 0013](adr/0013-shared-workflow-releases.md)) |

## Where decisions live

- Every repo: [deterministic checks](deterministic-checks.md)
- Infrastructure: [docs/adr](adr/) in this repo
- API: `docs/adr` in [steel-ledger-api](https://github.com/joncripe/steel-ledger-api/tree/main/docs/adr)
- Web: `docs/adr` in [steel-ledger-web](https://github.com/joncripe/steel-ledger-web/tree/main/docs/adr)
- iOS: `docs/adr` in [steel-ledger-ios](https://github.com/joncripe/steel-ledger-ios/tree/main/docs/adr)
