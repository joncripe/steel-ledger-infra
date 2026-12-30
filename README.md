# steel-ledger-infra

<img src=".github/crest.svg" alt="The Steel Ledger crest" align="right" width="110">

[![Terraform PR](https://img.shields.io/github/actions/workflow/status/joncripe/steel-ledger-infra/terraform-pr.yml?label=Terraform%20PR&labelColor=434f5e)](https://github.com/joncripe/steel-ledger-infra/actions/workflows/terraform-pr.yml)
[![Terraform apply](https://img.shields.io/github/actions/workflow/status/joncripe/steel-ledger-infra/terraform-apply.yml?branch=main&label=Terraform%20apply&labelColor=434f5e)](https://github.com/joncripe/steel-ledger-infra/actions/workflows/terraform-apply.yml)
[![Infra health](https://img.shields.io/github/actions/workflow/status/joncripe/steel-ledger-infra/infra-health.yml?branch=main&label=Infra%20health&labelColor=434f5e)](https://github.com/joncripe/steel-ledger-infra/actions/workflows/infra-health.yml)

The Steel Ledger is a portal for an armored combat team. This repo is the armory behind it: the AWS infrastructure for the web app and API, plus a rentable Mac for iOS work, written in Terraform.

Held together by thoughts, prayers, and point ties.

**Stack:** Terraform · AWS (VPC, RDS Postgres, S3, CloudFront, Route 53, ACM, Secrets Manager, ECR, ECS Fargate, API Gateway, IAM) · GitHub Actions with OIDC · tflint · Checkov

- [What the project is and how the repos fit together](docs/scope.md)
- [Architecture diagram](#the-plan)
- [Decisions](docs/adr/)
- [Metrics](https://joncripe.github.io/steel-ledger-infra/)

## The plan

```mermaid
graph LR
    Web[Web app] -.->|DNS lookup| R53[Route 53]
    App[iOS app] -.->|DNS lookup| R53
    Web --> CF[CloudFront + S3<br/>web client]
    GW[API Gateway] -->|VPC link| API
    subgraph VPC
        subgraph pub[Public subnets]
            API[API<br/>ECS Fargate]
        end
        subgraph priv[Private subnets]
            DB[(Postgres<br/>RDS)]
        end
    end
    Web --> GW
    App --> GW
    API --> DB
    API ---> SM[Secrets Manager]
    API ---> ECR[ECR]
    API ---> Google[Google sign-in]

    classDef web fill:#3178c6,stroke:#c9a24b,stroke-width:2px,color:#fff
    classDef ios fill:#f05138,stroke:#c9a24b,stroke-width:2px,color:#2b1d0e
    classDef api fill:#238636,stroke:#c9a24b,stroke-width:2px,color:#fff
    classDef infra fill:#844fba,stroke:#c9a24b,stroke-width:2px,color:#fff
    classDef data fill:#d4a72c,stroke:#7a5a1e,stroke-width:2px,color:#2b1d0e
    classDef other fill:#f1e3c0,stroke:#8a6a35,stroke-width:2px,color:#2b1d0e
    class Web web
    class App ios
    class API api
    class R53,CF,GW infra
    class DB,SM,ECR data
    class Google other
    style VPC fill:#a67c3326,stroke:#a67c33,stroke-width:3px
    style pub fill:#a67c3326,stroke:#a67c33,stroke-dasharray:6 4
    style priv fill:#a67c3326,stroke:#a67c33,stroke-dasharray:6 4
    linkStyle default stroke:#a67c33,stroke-width:2px
```

Built so far: web hosting in every env, plus the VPC, database and API hosting in dev.

## How changes ship

PR → checks + plan comment → merge to main → dev applies → click to promote stage / prod

PR checks: `fmt` · `conventions` · `comments` · `validate` · `tflint` · `Checkov` · `plan`

## Poke around

| Folder | What's in it |
|---|---|
| [`bootstrap/`](bootstrap/) | State bucket, OIDC, CI roles and their guardrails, ECR, budget alert. Applied by hand. |
| [`environments/`](environments/) | One root per env: `dev`, `stage`, `prod`, `dev-mac`. Stage and prod only have the web site for now. |
| [`modules/`](modules/) | `network`, `database`, `api-service`, `static-site`, `ec2-mac-dev` |
| [`.github/`](.github/) | PR, apply, nightly health, Claude review and release workflows |

## Decisions

| Area | Decisions |
|---|---|
| Cloud | [AWS over Azure](docs/adr/0002-aws-vs-azure.md) · [EC2 Mac](docs/adr/0003-mac-access-ec2.md) |
| State | [S3 state locking](docs/adr/0004-s3-native-state-locking.md) · [Bootstrap state](docs/adr/0007-bootstrap-state-in-s3.md) |
| CI and access | [GitHub OIDC](docs/adr/0005-github-oidc-for-ci.md) · [Plan/apply roles](docs/adr/0008-ci-plan-apply-role-split.md) · [Promotion](docs/adr/0009-ci-apply-and-promotion.md) · [Workflow releases](docs/adr/0013-shared-workflow-releases.md) |
| Network and data | [VPC without NAT](docs/adr/0010-vpc-no-nat-and-rds.md) |
| Web | [DNS and static hosting](docs/adr/0011-dns-and-static-web-hosting.md) |
| Monitoring | [Alerting (proposed)](docs/adr/0012-alerting-cloudwatch-email.md) |
| Compute | [API on Fargate](docs/adr/0014-api-hosting.md) · [App Runner (superseded)](docs/adr/0001-app-runner-vs-fargate.md) · [Shared ECR](docs/adr/0006-shared-ecr-registry.md) |

## Rent-a-Mac

The iOS app builds on GitHub's Mac runners. For hands-on Xcode work, [`environments/dev-mac`](environments/dev-mac/) spins up an EC2 Mac (`mac2.metal`) on demand, reached over an SSH tunnel to VNC. Apple's licensing means a 24-hour minimum bill, so it stays off unless it's needed.

Setup and connecting: [docs/mac-setup.md](docs/mac-setup.md)

## Built with AI

I build this with Claude Code as a coding assistant. I make the design decisions, review the changes, and own the result. The reasoning is in the [decision records](docs/adr/).
