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
| API on infra | The [container contract](#api-container) below. Each deploy starts from the newest task definition revision ([ADR 0014](adr/0014-api-hosting.md)) |
| Every app repo on infra | The shared [Claude review workflow](../.github/workflows/claude-review.yml), called by major version, such as `@v1` ([ADR 0013](adr/0013-shared-workflow-releases.md)) |

### API container

- **Image:** in the shared ECR repository `steel-ledger-api`, tagged with the full commit SHA and promoted by tag ([ADR 0006](adr/0006-shared-ecr-registry.md)). Built for `linux/arm64`, runs as a non-root user, and can't write to its own filesystem.
- **Port:** 8000. `GET /health` returns 200 without touching the database, and `GET /hello-there` needs it. `python` is on the path, because ECS runs the health check with it.
- **Database:** `DATABASE_URL` has no username or password, and requires TLS checked against `/app/rds-global-bundle.pem`, which the image includes. `DATABASE_SECRET_ARN` names the secret that holds the username and password. The API reads it for each new database connection, because RDS changes the password every 7 days ([ADR 0010](adr/0010-vpc-no-nat-and-rds.md)).
- **Deploys:** take the newest task definition revision, swap in the image, register it, run migrations with it, then update the service. Skip the push if the tag is already in ECR, because tags can't be overwritten.
- **Migrations:** the same image and task definition, with the command changed to `alembic upgrade head`.
- **Names:** cluster `steel-ledger-<env>`, service and task family `steel-ledger-<env>-api`, container `api`, deploy role `steel-ledger-<env>-api-deploy`.
- **CORS:** the API answers it. The gateway passes every request through.

## Where decisions live

- Every repo: [deterministic guardrails](deterministic-guardrails.md)
- Infrastructure: [docs/adr](adr/) in this repo
- API: `docs/adr` in [steel-ledger-api](https://github.com/joncripe/steel-ledger-api/tree/main/docs/adr)
- Web: `docs/adr` in [steel-ledger-web](https://github.com/joncripe/steel-ledger-web/tree/main/docs/adr)
- iOS: `docs/adr` in [steel-ledger-ios](https://github.com/joncripe/steel-ledger-ios/tree/main/docs/adr)
