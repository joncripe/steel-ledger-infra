# ADR 0011: DNS layout and static web hosting

## Status
Accepted

## Context
TSL-55 registered `steelledger.app` through Route 53 Domains, which also created its hosted zone by hand. TSL-43 is the first ticket to serve something on the domain: the React/Vite web client. Every later environment and the API (TSL-18) will need names under the same domain, so the DNS layout has to be settled once, before the first record goes in.

Constraints:
- `.app` is on browsers' HSTS preload list, so every name under it is HTTPS-only. Nothing can be served over plain HTTP, even briefly.
- All environments share one AWS account (ADR 0008). Each env's CI apply role must only be able to change its own names.
- The zone and the registration are the one thing that can take the whole domain offline, or lose it. CI must never be able to change them.

## Decision
**Hostnames**

| Env | Web | API |
|---|---|---|
| prod | `steelledger.app` (`www.` redirects to it) | `api.steelledger.app` |
| stage | `stage.steelledger.app` | `api.stage.steelledger.app` |
| dev | `dev.steelledger.app` | `api.dev.steelledger.app` |

Reserved, not to be used for anything else: `dev`, `stage`, `api`, `www`, `admin`, `app`, `status`, `mail`. Cookies are host-only (no `Domain=` attribute), so a cookie set by one hostname is never sent to another.

**Zones** (`bootstrap/dns.tf`, hand-applied)
- The apex zone is imported, not recreated, with `prevent_destroy`. The registration points at its name servers, so recreating it would take the domain offline until the registration was fixed by hand.
- dev and stage each get their own delegated subzone (`dev.steelledger.app`, `stage.steelledger.app`), joined to the apex by an NS record. prod has no subzone: its records live in the apex zone.
- A CAA record on the apex allows only Amazon's certificate authorities (`amazon.com`, `amazontrust.com`, `awstrust.com`, `amazonaws.com`) to issue certs. Subzones have none of their own, so CAs fall back to it.
- Env roots find their zone with `data "aws_route53_zone"` by name. They can't read bootstrap's state (ADR 0008), and a name lookup needs no extra permissions.

**Registration** (`bootstrap/dns.tf`)
- Imported as `aws_route53domains_registered_domain`, with `prevent_destroy`. Auto-renew, transfer lock and all four privacy flags are pinned in code, so a console change shows up as drift in the next bootstrap plan. This resource doesn't register or pay for anything.

**CI permissions** (`bootstrap/ci-policies.tf`)
- Every CI role gets three Deny statements: no creating, deleting or reconfiguring any zone (`NoZoneChanges`, `NoZoneCreateOrDelete`), except the private one Cloud Map manages for the API (ADR 0014); no NS or SOA record changes anywhere (`NoZoneWiringRecords`); and no domain registration changes (`NoDomainChanges`). Reading stays allowed, so plan can check for drift.
- Every env's apply role can build its web site. It may only write A, AAAA and CNAME records for its own names, and only request certs for them. dev and stage own everything in their subzone. prod shares the apex zone, so it's limited to `steelledger.app`, `www` and their cert validation records.
- Web bucket writes are pinned to the bucket's ARN, so its name is fixed: `steel-ledger-<env>-web`. The apply roles can't upload to it.
- CloudFront's Create calls (distribution, origin access control, response headers policy, and prod's function) can't be limited to an ARN, so they're allowed on `*` in us-east-1. Everything after create is pinned to this account's CloudFront resources, and the environment-tag Denies still apply to the distribution. Origin access controls and response headers policies can't be tagged. dev applies from any branch, so it's pinned to its own two by ID.
- The write permissions are managed policies, not inline. All of a role's inline policies share one 10,240-byte cap, and `dev-apply` passed it once the web actions were added. A managed policy has its own 6,144-character cap, and a role can attach 10. Web, infra and the tag Denies are separate policies.

**Web hosting** (`modules/static-site`, called from each env root)
- A private S3 bucket: public access block, ACLs off (`BucketOwnerEnforced`), SSE-S3, versioning, and a lifecycle rule that expires old versions after 30 days and abandoned uploads after 7.
- CloudFront in front, reading through Origin Access Control. The bucket policy allows `s3:GetObject` only for this one distribution (`AWS:SourceArn`).
- HTTPS only (redirect), TLS 1.2 minimum (`TLSv1.2_2021`), the env's own ACM cert (us-east-1, DNS-validated by Terraform), and A/AAAA alias records.
- A response headers policy on every response: HSTS (1 year, including subdomains), a strict Content-Security-Policy, `X-Content-Type-Options`, `X-Frame-Options: DENY` and a strict referrer policy.
- SPA routing: S3's 403 and 404 for a missing path return `/index.html` with status 200. A private bucket answers 403 for a missing file, so both codes are mapped.
- AWS's managed `CachingOptimized` cache policy. The web deploy sets `Cache-Control: no-cache` on `index.html` so deploys show up quickly.
- Site files are not managed by Terraform. The web repo's CI uploads them.
- In prod, a CloudFront Function redirects `www` to the apex.

**Web deploys** (`bootstrap/web-deploy.tf`)
- One role per env, `steel-ledger-<env>-web-deploy`, trusted only by the web repo's matching GitHub Environment. stage and prod also require `main`; dev accepts any branch, like infra's dev (ADR 0009).
- Each role can upload to its own bucket and clear its own distribution's cache. It can't read, list or delete.

## Consequences
Costs: $0.50/mo per hosted zone (the apex, plus one per env subzone). The CloudFront always-free tier and free ACM public certs cover dev's traffic.

Each environment's DNS changes are limited to its own names, so a mistake in dev can't affect prod's records, and no pipeline can change the zones or the registration. Deploys never delete, so old assets pile up slowly in the bucket, and pages opened before a deploy keep working.

Trade-offs, to revisit before prod has real users:
- **No DNSSEC.** It needs a KMS signing key (about $1/mo) and a DS record at the registry. A lost or mis-rotated key takes the whole domain offline.
- **No Route 53 query logging.** It bills per query, and nothing reads it yet.
- **No WAF.** About $6/mo plus per-request fees, for a static site that takes no input. Revisit when the site accepts user input.
- **No CloudFront or S3 access logs.** They need another bucket, and nothing reads them yet.
- **No origin failover or cross-region replication.** The files can be rebuilt from the web repo in minutes.
- **SSE-S3, not KMS.** The files are public site assets.
- **No geo restriction.** The site is public.
- Importing the registration puts the registrant's contact details in bootstrap state. Of the CI roles, only `bootstrap-plan` can read that state.
- Mapping 403 and 404 to `index.html` hides real origin errors from users, who see the app instead of an error page.
- stage's and prod's apply roles can change any env's origin access controls and response headers policies, dev's included, because those can't be tagged. Both only run from `main`.
- If dev's origin access control or response headers policy is ever recreated, its new ID has to be updated in bootstrap by hand.
