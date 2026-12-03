# 02. Identity and access

Almost every AWS incident I have worked started with a credential, not a vulnerability: a leaked access key in a repo, a role trust policy that trusted too much, or a CI token that any branch could mint.

## People use Identity Center (AWS-IAM-01)

Federate IAM Identity Center to your corporate IdP (Entra ID, Okta, Google). People get short lived role sessions through permission sets. Joiners and leavers are handled in the IdP. MFA and device rules come from the IdP's sign-in policy.

IAM users for people are the thing to remove. Check per account:

```bash
aws iam generate-credential-report >/dev/null
aws iam get-credential-report --query Content --output text | base64 -d > cred.csv
# columns: user, ..., password_enabled (4), ..., mfa_active (8), access_key_1_active (9), access_key_1_last_rotated (10) ...
awk -F, 'NR>1 && $4=="true" {print $1}' cred.csv
```

Anything printed that is not a documented break glass user is a finding.

## Access keys (AWS-IAM-02)

Long lived keys leak. They end up in laptops, CI variables, Docker layers, and Slack. Replace them:

| Caller | Use instead |
| --- | --- |
| Engineer on a laptop | `aws sso login` with Identity Center profiles |
| EC2, ECS, Lambda, EKS | Instance profile, task role, execution role, Pod Identity or IRSA |
| GitHub Actions, GitLab CI, other CI | OIDC federation to a role (AWS-IAM-08) |
| On premises server | IAM Roles Anywhere with your private CA |
| Third party SaaS | Cross account role with ExternalId (AWS-IAM-07) |

For keys that must stay, record owner, reason, and rotation date. Alert on keys older than 90 days. The baseline SCP (AWS-ORG-04) blocks new IAM users and keys except from the security admin role.

## Break glass (AWS-IAM-03)

Plan for Identity Center or the IdP being unavailable. Options:

- Two IAM users in the management account with hardware MFA and a policy that only allows assuming a break glass role, credentials in separate sealed storage.
- Management account root with hardware MFA, as the last resort.

Test twice a year. Every use triggers the alert from AWS-DET-04 and a post use review. Rotate after each use.

## Standing admin (AWS-IAM-04)

Nobody needs `AdministratorAccess` in production every day. Use temporary elevated access (Identity Center TEAM, your IdP's access request workflow, or a ticket gated group). Elevation is time boxed, has an approver, and lands in the logs with the ticket id in the session name where possible.

Permission set design:

- `ReadOnly` for most people in prod.
- A team specific `Operator` set that covers the services that team runs.
- `Admin` only through elevation.
- Set session duration to the shortest that works, often 1 to 4 hours.

## Access Analyzer (AWS-IAM-05, AWS-IAM-06)

An organization analyzer for external access lists every resource shared outside your zone of trust: buckets, roles, KMS keys, Lambda functions, SQS queues, secrets, snapshots, and more.

```bash
aws accessanalyzer list-analyzers --type ORGANIZATION --query 'analyzers[].{name:name,status:status}'
aws accessanalyzer list-findings-v2 --analyzer-arn <arn> --filter '{"status":{"eq":["ACTIVE"]}}' \
  --query 'findings[].{resource:resource,type:resourceType}'
```

Triage each finding: fix it, or archive it with a rule that names the reason. An unreviewed finding list is how a public snapshot sits for a year.

Unused access analyzers report roles, keys, and permissions that have not been used. Remove what has been idle for 90 days. Last accessed data on each role is the free alternative. (AWS-IAM-06)

## Role trust policies (AWS-IAM-07)

The trust policy decides who can become the role. Review these more carefully than permission policies.

Bad:

```json
{ "Effect": "Allow", "Principal": { "AWS": "*" }, "Action": "sts:AssumeRole" }
```

Better, for roles used inside your org:

```json
{
  "Effect": "Allow",
  "Principal": { "AWS": "*" },
  "Action": "sts:AssumeRole",
  "Condition": {
    "StringEquals": { "aws:PrincipalOrgID": "o-exampleorgid" },
    "ArnLike": { "aws:PrincipalArn": "arn:aws:iam::*:role/deploy-*" }
  }
}
```

For vendors, trust their account id only, and require the ExternalId they give you per customer. This stops the confused deputy case where another of their customers points the vendor at your role.

```json
{
  "Effect": "Allow",
  "Principal": { "AWS": "arn:aws:iam::444455556666:root" },
  "Action": "sts:AssumeRole",
  "Condition": { "StringEquals": { "sts:ExternalId": "vendor-supplied-unique-id" } }
}
```

Use [templates/third-party-role-review.md](../templates/third-party-role-review.md) when onboarding a vendor.

## CI/CD federation (AWS-IAM-08)

OIDC from CI removes stored keys, but a loose trust policy lets any repo or branch on the platform assume your deploy role. For GitHub Actions:

```json
{
  "Effect": "Allow",
  "Principal": { "Federated": "arn:aws:iam::111122223333:oidc-provider/token.actions.githubusercontent.com" },
  "Action": "sts:AssumeRoleWithWebIdentity",
  "Condition": {
    "StringEquals": {
      "token.actions.githubusercontent.com:aud": "sts.amazonaws.com",
      "token.actions.githubusercontent.com:sub": "repo:example-org/payments-api:environment:production"
    }
  }
}
```

Rules:

- Always constrain `sub`. Missing or `repo:example-org/*` lets any repo in the org, and any branch, deploy.
- Prefer `environment:<name>` subjects and protect that environment with required reviewers. A `ref:refs/heads/main` subject is fine when branch protection is enforced.
- One role per repo and environment. Do not share a deploy role across services.
- Do not use `pull_request_target` workflows with roles that can deploy.

The same pattern applies to GitLab (`project_path:...:ref_type:branch:ref:main`), Bitbucket, and Terraform Cloud. Each issuer has its own claim names, so check them.

## Permissions boundaries and PassRole (AWS-IAM-09)

If developers or pipelines can create roles, they can create a role with more access than they have. Require a boundary:

```json
{
  "Sid": "CreateRoleOnlyWithBoundary",
  "Effect": "Allow",
  "Action": ["iam:CreateRole", "iam:PutRolePermissionsBoundary"],
  "Resource": "arn:aws:iam::*:role/app-*",
  "Condition": {
    "StringEquals": { "iam:PermissionsBoundary": "arn:aws:iam::111122223333:policy/app-boundary" }
  }
}
```

Also deny changing or deleting the boundary policy itself, and deny `iam:PassRole` on admin and security roles. PassRole to an admin role plus `ec2:RunInstances` or `lambda:CreateFunction` is privilege escalation.

## Policy checks in CI (AWS-IAM-10)

Run Access Analyzer policy validation on every IAM change in infrastructure code:

```bash
aws accessanalyzer validate-policy --policy-type IDENTITY_POLICY --policy-document file://policy.json \
  --query 'findings[?findingType==`ERROR` || findingType==`SECURITY_WARNING`]'
```

Add custom checks (`check-no-new-access`, `check-access-not-granted`) for sensitive actions like `iam:*`, `sts:AssumeRole` on `*`, `kms:Decrypt` on `*`, and `s3:*` on production buckets. Fail the PR, do not just comment.

## Remaining IAM users (AWS-IAM-11)

For any IAM user that must keep a password: MFA required, password policy of at least 14 characters, and a policy that denies everything except MFA self management until MFA is present (`aws:MultiFactorAuthPresent`).
