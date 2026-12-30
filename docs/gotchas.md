# Gotchas

Facts the code can't show. The code points here where one applies.

## bootstrap/

- **`apigateway:TagResource`:** AWS's permission reference doesn't list it, but creating a VPC link or stage with tags fails without it.
- **Budget email:** create the parameter by hand before the first plan. Use `String`, because CI's `ReadOnlyAccess` can't decrypt a `SecureString`. AWS then emails that address to confirm it.

  ```
  aws ssm put-parameter --name /steel-ledger/budget-alert-email --type String --value "<your email>"
  ```

- **Apex zone comment:** it matches what the registrar set. The provider's default would show up as a change.
- **OIDC contexts:** a job that sets `environment:` gets an `environment:<name>` subject, so it can't use a plan role.
- **OIDC thumbprint:** left out on purpose. AWS checks GitHub's certificates against its own list, and the provider has allowed this since 5.81.
- **`rds:CreateDBSnapshot`:** missing because dev skips the final snapshot. Add it when stage or prod joins `infra_envs`.
- **`AWSServiceRoleForRDS`:** AWS creates this role with the account's first RDS instance, using the caller's permissions.
- **Service-linked roles for ECS and API Gateway:** an account can only have one of each, so creating them fails if AWS or someone else already did. Import them if so.
- **API role and namespace edits:** CI can't change the API roles' trust policy or description, or the Cloud Map namespace's description. Apply those by hand.
- **CloudFront region:** CloudFront is global, but IAM sees its calls as `us-east-1`, so the region condition holds.
- **Environment tag Denies:** untagged resources don't match, so they aren't blocked.

## modules/

- **First API apply:** Terraform doesn't wait for the task, so it can succeed while the API is down. Check `/health` and `/hello-there` afterwards.
- **Idle VPC link:** after 60 days without a request, API Gateway puts it to sleep. The next requests fail for a few minutes while it wakes.
- **API security group description:** AWS can't edit one, so changing the text would replace the group.
- **Availability zones:** the caller lists them. A lookup can change when AWS adds or retires a zone, which would move subnets. Subnets are keyed by zone name so their addresses stay stable.
- **`rds.force_ssl`:** `apply_method` matches what AWS stores. Without it, every plan shows a change that does nothing.
- **Major Postgres upgrades:** these need a new parameter group, built before the old one is deleted. Changing `engine_version` is the deliberate step. Without `allow_major_version_upgrade`, the apply stops halfway.
- **HSTS `preload`:** Checkov (CKV_AWS_259) expects it. It changes nothing for visitors, because all of `.app` is already preloaded.

## .github/

- **Run workflow and schedules:** GitHub ignores both until the file is on `main`. That's why Infra health also runs on PRs that change it.
- **Environment names:** the Run workflow list and the run's title in `terraform-apply.yml` repeat what's in `terraform-roots.json`. Change them together.
- **`-lock=false` in PR plans:** the plan role can't write the lock file, and a read-only plan doesn't need it.
- **`-detailed-exitcode`:** 0 means no changes, 2 means changes and 1 means an error.
- **Plan before apply:** the apply job makes its own plan. `main` may have moved since the PR's.
- **Waiting applies:** GitHub keeps only the newest one per environment. That's fine, because it applies the latest `main`.
- **Claude review and `id-token: write`:** left out on purpose. A PR job that has it can ask for AWS credentials.
- **Claude review on fork and Dependabot PRs:** skipped, because they don't get the API key.
- **Dependabot folders:** `/` only covers `.github/workflows`, so the shared action is listed too.
