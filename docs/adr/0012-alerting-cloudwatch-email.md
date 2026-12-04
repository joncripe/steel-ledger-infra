# ADR 0012: Alerting with CloudWatch alarms and email

## Status
Proposed. To be built with the API's compute (TSL-18).

## Context
Today the only signals are the AWS Budgets alert and the nightly Infra health check, which only proves CI can log in. Nothing alerts when the database or the API is unhealthy. This is a solo project with no on-call rotation, so alerts need to reach one inbox, not a pager.

## Decision
- One SNS topic per environment with an email subscription. The address is read from SSM Parameter Store, the same way the budget alert does it, so it stays out of the public repo.
- CloudWatch alarms in Terraform, next to the resource they watch:

| Resource | Alarm when |
|---|---|
| RDS | CPU above 80% for 15 minutes |
| RDS | Free storage below 2 GB |
| Load balancer | Any 5xx responses from the API |
| Load balancer | Any unhealthy targets |
| ECS service | Running tasks below the desired count |

- Every environment gets the same alarms, so they're proven in dev before prod relies on them.

## Consequences
Cheap and simple: CloudWatch bills about $0.10 per alarm per month, and there's nothing new to run.

Trade-offs:
- Email only. No paging, dashboards or SLOs. Revisit when someone other than the developer depends on the app.
- Thresholds are first guesses and will need tuning once there's real traffic.
