# Scope

The Steel Ledger is a portal for an armored combat team, from event planning to armor lending. It starts small and grows the features the team asks for.

## The plan

**Web features first. The iOS pipeline comes early, the iOS features later.**

| Stage | What |
|---|---|
| Web portal MVP | Public team pages that need no login, then Google sign-in and a landing page for members |
| Team features | Whatever the team needs next, e.g. events, armor lending |
| iOS pipeline | A one-screen SwiftUI app with PR checks and TestFlight builds, all on GitHub's Mac runners. A [Rent-a-Mac](mac-setup.md) is there if one is needed. |
| iOS features | Same API, adds Sign in with Apple |

## Repos

| Repo | What |
|---|---|
| [steel-ledger-infra](https://github.com/joncripe/steel-ledger-infra) | AWS infrastructure and the CI that deploys it (this repo) |
| [steel-ledger-api](https://github.com/joncripe/steel-ledger-api) | Vapor (Swift) REST API and Postgres |
| [steel-ledger-web](https://github.com/joncripe/steel-ledger-web) | React + Vite web client |
| [steel-ledger-ios](https://github.com/joncripe/steel-ledger-ios) | SwiftUI iOS app |

The web and iOS apps both talk to the API. The API and its database are hosted on the AWS infrastructure in this repo. See [the plan diagram](../README.md#the-plan).

## Where decisions live

- Every repo: [deterministic checks](deterministic-checks.md)
- Infrastructure: [docs/adr](adr/) in this repo
- API: `docs/adr` in [steel-ledger-api](https://github.com/joncripe/steel-ledger-api/tree/main/docs/adr)
- Web: `docs/adr` in [steel-ledger-web](https://github.com/joncripe/steel-ledger-web/tree/main/docs/adr)
- iOS: `docs/adr` in [steel-ledger-ios](https://github.com/joncripe/steel-ledger-ios/tree/main/docs/adr)
