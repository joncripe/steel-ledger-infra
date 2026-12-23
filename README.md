# steel-ledger-infra
[![Terraform PR](https://github.com/joncripe/steel-ledger-infra/actions/workflows/terraform-pr.yml/badge.svg)](https://github.com/joncripe/steel-ledger-infra/actions/workflows/terraform-pr.yml)
[![Terraform apply](https://github.com/joncripe/steel-ledger-infra/actions/workflows/terraform-apply.yml/badge.svg?branch=main)](https://github.com/joncripe/steel-ledger-infra/actions/workflows/terraform-apply.yml)
[![Infra health](https://github.com/joncripe/steel-ledger-infra/actions/workflows/infra-health.yml/badge.svg?branch=main)](https://github.com/joncripe/steel-ledger-infra/actions/workflows/infra-health.yml)

Held together by thoughts, prayers, and point ties

The Steel Ledger is a portal for an armored combat team, from event planning to armor lending. This repo is the armory behind it: every bit of AWS the web app, API and iOS app stand on, forged in Terraform and shipped through CI.

**Stack:** Terraform · AWS (VPC, RDS Postgres, S3, CloudFront, Route 53, ACM, Secrets Manager, ECR, IAM; next up: ECS Fargate) · GitHub Actions with OIDC · tflint · Checkov

## Poke around

| Folder | What's in it |
|---|---|
| [`bootstrap/`](bootstrap/) | State bucket, OIDC, CI roles and their guardrails, ECR, budget alert. Applied by hand. |
| [`environments/`](environments/) | One root per env: `dev`, `stage`, `prod`, `dev-mac`. Stage and prod only have the web site for now. |
| [`modules/`](modules/) | `network`, `database`, `static-site`, `ec2-mac-dev` |
| [`.github/`](.github/) | PR, apply and nightly health workflows |
| [`docs/scope.md`](docs/scope.md) | What the project is and how the repos fit together |
| [`docs/adr/`](docs/adr/) | Why things are the way they are |

## The plan

```mermaid
graph LR
    Users[Web + iOS apps] -.->|DNS lookup| R53[Route 53]
    Users --> CF[CloudFront + S3<br/>web client]
    subgraph VPC
        subgraph pub[Public subnets]
            ALB[Load balancer] --> API[Vapor API<br/>ECS Fargate]
        end
        subgraph priv[Private subnets]
            DB[(Postgres<br/>RDS)]
        end
    end
    Users --> ALB
    API --> DB
    API --> SM[Secrets Manager]
    API --> Google[Google sign-in]
    ECR[ECR] --> API
```

Built so far: web hosting in every env, plus the VPC, RDS, Secrets Manager and ECR in dev. The API is next.

## How changes ship

PR → checks + plan comment → merge to main → dev applies → click to promote stage / prod

PR checks: `fmt` · `validate` · `tflint` · `Checkov` · `plan`

## Decisions

| Area | Decisions |
|---|---|
| Cloud | [AWS over Azure](docs/adr/0002-aws-vs-azure.md) · [EC2 Mac](docs/adr/0003-mac-access-ec2.md) |
| State | [S3 state locking](docs/adr/0004-s3-native-state-locking.md) · [Bootstrap state](docs/adr/0007-bootstrap-state-in-s3.md) |
| CI and access | [GitHub OIDC](docs/adr/0005-github-oidc-for-ci.md) · [Plan/apply roles](docs/adr/0008-ci-plan-apply-role-split.md) · [Promotion](docs/adr/0009-ci-apply-and-promotion.md) |
| Network and data | [VPC without NAT](docs/adr/0010-vpc-no-nat-and-rds.md) |
| Web | [DNS and static hosting](docs/adr/0011-dns-and-static-web-hosting.md) |
| Monitoring | [Alerting (proposed)](docs/adr/0012-alerting-cloudwatch-email.md) |
| Compute | [App Runner (superseded)](docs/adr/0001-app-runner-vs-fargate.md) · [Shared ECR](docs/adr/0006-shared-ecr-registry.md) |

## Rent-a-Mac

No Mac, no Xcode, no iOS app. [`environments/dev-mac`](environments/dev-mac/) spins up an EC2 Mac (`mac2.metal`) on demand, reached over an SSH tunnel to VNC. Apple's licensing means a 24-hour minimum bill, so it stays off until there's real iOS work to do.

Setup and connecting: [docs/mac-setup.md](docs/mac-setup.md)
