# ADR 0003: AWS EC2 Mac instance over purchasing hardware

## Status
Accepted

## Context
SwiftUI development requires Xcode, which requires macOS, which wasn't available locally. Three options considered: purchase a Mac (e.g., M4 MacBook Air), short-term cloud rental (MacInCloud/MacStadium), or an AWS EC2 Mac instance provisioned via Terraform.

## Decision
AWS EC2 Mac instance.

## Consequences
No upfront hardware cost, and provisioning via Terraform keeps it consistent with the rest of the project's infra-as-code approach rather than being a separate, unrelated workflow. Trade-off: Apple licensing requires a 24-hour minimum reservation per instance (not built for quick hourly bursts), and Xcode can't debug on a physical iPhone, because the phone can't be plugged into a data-center Mac. Features that need real hardware are tested through TestFlight builds, which is a slower loop (roughly 20-60 minutes per round trip).
