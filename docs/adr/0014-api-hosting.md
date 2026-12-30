# ADR 0014: API on ECS Fargate behind API Gateway

## Status
Accepted

## Context
The API is one container image (ADR 0006) that needs HTTPS at `api.dev.steelledger.app` and a path to the database. The usual front door, an Application Load Balancer, costs about $24/mo with its public IPs, about as much as the API and the database combined.

## Decision
**Front door: an API Gateway HTTP API**
- A VPC link carries requests into the VPC, and Cloud Map tells it which tasks are running.
- The custom hostname is the only way in. Requests are capped at 50 per second, because each one is billed.

**Compute: one regular Fargate task on standard ECS**
- ARM64, 0.25 vCPU, 0.5 GB.
- Not Spot. It would save about $5/mo, but AWS can stop a Spot task at two minutes' notice and may have no room for a new one.
- Not Express Mode, which creates its own load balancer.
- A deploy waits for the new task to be healthy before stopping the old one, and rolls back if it keeps failing.

**Who owns what**
- Terraform owns the service and every task setting. The API's CI only changes the image, following the [container contract](../scope.md#api-container).
- A settings change in Terraform goes live on the next API deploy. To roll it out sooner, re-run the last one.
- Old task definition revisions are kept, so a rollback has something to go back to. The first plan fails until `first_image_tag` is in ECR.

**Permissions**
- CI can create only the API's two roles, under a permissions boundary it can't change.
- CI still can't create or delete hosted zones (ADR 0011), except through Cloud Map, for its private namespace.

## Consequences
About $11.50/mo in us-east-1: the task ($7.21), its public IPv4 address ($3.65) and Cloud Map ($0.60). API Gateway adds $1 per million requests.

**Add a load balancer when** the API needs WAF, requests over 30 seconds or 10 MB, several tasks, or more than about 20 million requests a month.

**Before stage or prod gets an API:**
- Only allow image pushes from `main`, or promote by digest. Today a dev branch can claim another commit's tag.
- Limit `dev-apply` to its own gateway by ID. Gateway tags can't be protected.

Trade-offs:
- One task means no spare. A crash can take the API down for a minute or so.
- API Gateway doesn't drain connections, so a request can fail during a deploy.
- Traffic from the VPC link to the task is plain HTTP inside the VPC.
- There are no gateway access logs or Container Insights. The app logs its own requests.
- dev accepts any branch (ADR 0009), and code run as the API can read the dev database password.
- If Terraform replaces the service, it runs `first_image_tag` until the next API deploy.
