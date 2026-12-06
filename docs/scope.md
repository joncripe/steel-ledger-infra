# Scope

The Steel Ledger is a portal for an armored combat team, from event planning to armor lending. It starts small and grows the features the team asks for.

## The plan

**Web first, iOS later.**

| Stage | What | Status |
|---|---|---|
| Web portal MVP | Sign in with Google, then an authenticated team landing page | Not started |
| Team features | Whatever the team needs next, e.g. events, armor lending | Not scoped yet |
| iOS app | Same API, adds Sign in with Apple. Built on a [Rent-a-Mac](mac-setup.md). | Deferred |

## Repos

| Repo | What | Status |
|---|---|---|
| [steel-ledger-infra](https://github.com/joncripe/steel-ledger-infra) | AWS infrastructure and the CI that deploys it (this repo) | Live in dev |
| [steel-ledger-api](https://github.com/joncripe/steel-ledger-api) | Vapor (Swift) REST API and Postgres | Not started |
| [steel-ledger-web](https://github.com/joncripe/steel-ledger-web) | React + Vite web client | Not started |
| [steel-ledger-ios](https://github.com/joncripe/steel-ledger-ios) | SwiftUI iOS app | Deferred |

The web and iOS apps both talk to the API. The API and its database run on the AWS infrastructure in this repo. See [the plan diagram](../README.md#the-plan).

## Where decisions live

- Infrastructure: [docs/adr](adr/) in this repo
- API and app: `docs/adr` in [steel-ledger-api](https://github.com/joncripe/steel-ledger-api/tree/main/docs/adr)
- Data model: documented in steel-ledger-api once the API exists
